from datetime import date
from decimal import Decimal
from django.db.models import Q, Sum
from django.db import transaction, IntegrityError
from django.core.exceptions import ValidationError
from rest_framework import status
from rest_framework.views import APIView
from rest_framework.response import Response
from rest_framework_simplejwt.views import TokenObtainPairView

from catalog_customers.models import Customer, SerializedItem, Shop
from .models import InstallmentContract, InstallmentSchedule
from .services import PaymentService
from .serializers import (
    CustomTokenObtainPairSerializer,
    Customer360Serializer,
    CreateContractSerializer,
    ContractOverviewSerializer,
    EarlySettlementSerializer,
    OverdueScheduleRecoverySerializer,
)


class CustomTokenObtainPairView(TokenObtainPairView):
    serializer_class = CustomTokenObtainPairSerializer


class CustomerSearchView(APIView):
    """
    GET /api/v1/customers/search/?q=<query>
    Searches customers strictly within the cashier's assigned shop.
    """
    def get(self, request):
        query = request.query_params.get('q', '').strip()
        if not query:
            return Response(
                {"error": "Query parameter 'q' is required."},
                status=status.HTTP_400_BAD_REQUEST
            )

        # Secure multi-tenant resolution: fallback to shop 1 if unassigned superuser
        user_shop_id = getattr(request.user, 'shop_id', 1)

        customers = Customer.objects.filter(shop_id=user_shop_id).filter(
            Q(phone_primary__icontains=query) |
            Q(national_id__icontains=query) |
            Q(full_name__icontains=query) |
            Q(customer_id__icontains=query)
        ).prefetch_related('contracts__schedules', 'contracts__serialized_item__product')

        serializer = Customer360Serializer(customers, many=True)
        return Response(serializer.data, status=status.HTTP_200_OK)


class RecordPaymentAPIView(APIView):
    """
    POST /api/v1/payments/collect/
    Allocates cash counter receipts across schedules via FIFO.
    """
    def post(self, request):
        contract_identifier = request.data.get('contract_id')
        amount_raw = request.data.get('amount')
        manual_receipt_no = request.data.get('manual_receipt_no')
        notes = request.data.get('collector_notes', '')

        if not all([contract_identifier, amount_raw, manual_receipt_no]):
            return Response(
                {"error": "contract_id (or contract_number), amount, and manual_receipt_no are required."},
                status=status.HTTP_400_BAD_REQUEST
            )

        user_shop_id = getattr(request.user, 'shop_id', 1)

        contract = InstallmentContract.objects.filter(
            Q(contract_number=str(contract_identifier)) |
            (Q(id=contract_identifier) if str(contract_identifier).isdigit() else Q()),
            shop_id=user_shop_id
        ).first()

        if not contract:
            return Response(
                {"error": f"Contract '{contract_identifier}' not found."},
                status=status.HTTP_404_NOT_FOUND
            )

        try:
            amount = Decimal(str(amount_raw))
        except Exception:
            return Response({"error": "Invalid amount format."}, status=status.HTTP_400_BAD_REQUEST)

        receipt_slip = str(manual_receipt_no).strip()

        try:
            payment = PaymentService.record_payment(
                contract=contract,
                amount=amount,
                manual_receipt_no=receipt_slip,
                notes=notes
            )
        except ValidationError as e:
            msg = e.message_dict if hasattr(e, 'message_dict') else (e.message if hasattr(e, 'message') else str(e))
            return Response({"error": msg}, status=status.HTTP_400_BAD_REQUEST)
        except IntegrityError:
            return Response(
                {"error": f"Receipt slip '{receipt_slip}' has already been recorded for Contract {contract.contract_number}."},
                status=status.HTTP_400_BAD_REQUEST
            )

        return Response({
            "message": "Payment recorded successfully.",
            "payment_id": payment.id,
            "contract_number": contract.contract_number,
            "contract_remaining_balance": str(contract.remaining_balance),
            "contract_status": contract.status
        }, status=status.HTTP_201_CREATED)


class CreateContractAPIView(APIView):
    """
    POST /api/v1/contracts/create/
    Creates a new installment contract, calculates schedules, and locks inventory.
    """
    @transaction.atomic
    def post(self, request):
        serializer = CreateContractSerializer(data=request.data)
        if not serializer.is_valid():
            return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)

        data = serializer.validated_data

        # 1. Verify Shop (resolved from authenticated user, with fallback)
        shop_id = getattr(request.user, 'shop_id', data.get('shop_id', 1))
        try:
            shop = Shop.objects.get(id=shop_id)
        except Shop.DoesNotExist:
            return Response({"error": "Assigned shop not found."}, status=status.HTTP_404_NOT_FOUND)

        # 2. Verify Customer (matches DB id OR customer_id code)
        customer = Customer.objects.filter(
            Q(id=data['customer_id']) | Q(customer_id=str(data['customer_id'])),
            shop=shop
        ).first()

        if not customer:
            return Response(
                {"error": f"Customer '{data['customer_id']}' not found in Shop {shop.name}."},
                status=status.HTTP_404_NOT_FOUND
            )

        # 3. Verify Serialized Item with database row lock
        item = SerializedItem.objects.select_for_update().filter(
            Q(id=data['serialized_item_id']) | Q(serial_number=str(data['serialized_item_id'])),
            product__shop=shop
        ).first()

        if not item:
            return Response(
                {"error": f"Serialized item '{data['serialized_item_id']}' not found in Shop {shop.name}."},
                status=status.HTTP_404_NOT_FOUND
            )

        if item.status != 'IN_STOCK':
            return Response(
                {"error": f"Item '{item.serial_number}' is not available (Current status: {item.status})."},
                status=status.HTTP_400_BAD_REQUEST
            )

        # 4. Create Contract & Generate Schedules
        try:
            contract = InstallmentContract.objects.create(
                shop=shop,
                customer=customer,
                serialized_item=item,
                contract_number=data['contract_number'],
                tenure_months=data['tenure_months'],
                product_cash_price=data['product_cash_price'],
                down_payment=data['down_payment'],
                markup_percentage=data['markup_percentage'],
                status='ACTIVE'
            )
        except ValidationError as e:
            msg = e.message_dict if hasattr(e, 'message_dict') else (e.message if hasattr(e, 'message') else str(e))
            return Response({"error": msg}, status=status.HTTP_400_BAD_REQUEST)

        output_serializer = ContractOverviewSerializer(contract)
        return Response(output_serializer.data, status=status.HTTP_201_CREATED)


class EarlySettlementAPIView(APIView):
    """
    POST /api/v1/contracts/settle-early/
    Closes an active contract via lump-sum cash + markup discount write-off,
    releasing appliance ownership (SETTLED_OWNED) to the customer.
    """
    def post(self, request):
        serializer = EarlySettlementSerializer(data=request.data)
        if not serializer.is_valid():
            return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)

        data = serializer.validated_data
        contract_identifier = data['contract_id']
        user_shop_id = getattr(request.user, 'shop_id', 1)

        contract = InstallmentContract.objects.filter(
            Q(contract_number=str(contract_identifier)) |
            (Q(id=contract_identifier) if str(contract_identifier).isdigit() else Q()),
            shop_id=user_shop_id
        ).first()

        if not contract:
            return Response(
                {"error": f"Contract '{contract_identifier}' not found."},
                status=status.HTTP_404_NOT_FOUND
            )

        if contract.status == 'COMPLETED' or contract.remaining_balance <= Decimal('0.00'):
            return Response(
                {"error": f"Contract '{contract.contract_number}' is already settled."},
                status=status.HTTP_400_BAD_REQUEST
            )

        receipt_slip = data['manual_receipt_no'].strip()

        try:
            payment = PaymentService.settle_contract_early(
                contract=contract,
                cash_collected=data['cash_collected'],
                discount_amount=data['discount_amount'],
                manual_receipt_no=receipt_slip,
                notes=data.get('collector_notes', '')
            )
        except ValidationError as e:
            msg = e.message_dict if hasattr(e, 'message_dict') else (e.message if hasattr(e, 'message') else str(e))
            return Response({"error": msg}, status=status.HTTP_400_BAD_REQUEST)
        except IntegrityError:
            return Response(
                {"error": f"Receipt slip '{receipt_slip}' has already been recorded for Contract {contract.contract_number}."},
                status=status.HTTP_400_BAD_REQUEST
            )

        return Response({
            "message": "Contract settled early and ownership transferred.",
            "payment_id": payment.id,
            "contract_number": contract.contract_number,
            "cash_collected": str(data['cash_collected']),
            "discount_applied": str(data['discount_amount']),
            "contract_remaining_balance": str(contract.remaining_balance),
            "contract_status": contract.status,
            "serialized_item_status": contract.serialized_item.status if contract.serialized_item else None
        }, status=status.HTTP_200_OK)


class OverdueRecoveryDashboardAPIView(APIView):
    """
    GET /api/v1/contracts/overdue/
    Returns delinquent installment schedules, aging buckets, and recovery totals
    for the cashier/recovery officer's shop.
    """
    def get(self, request):
        user_shop_id = getattr(request.user, 'shop_id', 1)
        today = date.today()

        # Catch any unpaid schedule whose due_date has passed OR is explicitly marked OVERDUE
        overdue_qs = InstallmentSchedule.objects.filter(
            contract__shop_id=user_shop_id,
            contract__status__in=['ACTIVE', 'DEFAULTED'],
            remaining_due__gt=Decimal('0.00')
        ).filter(
            Q(status='OVERDUE') | Q(due_date__lt=today)
        ).select_related(
            'contract',
            'contract__customer',
            'contract__serialized_item__product'
        ).order_by('due_date', 'installment_number')

        # Compute high-level KPI metrics for dashboard header cards
        total_arrears = overdue_qs.aggregate(total=Sum('remaining_due'))['total'] or Decimal('0.00')

        bucket_totals = {
            "1_to_30_days": Decimal('0.00'),
            "31_to_60_days": Decimal('0.00'),
            "61_to_90_days": Decimal('0.00'),
            "90_plus_days": Decimal('0.00'),
        }

        for sched in overdue_qs:
            days = (today - sched.due_date).days if sched.due_date < today else 1
            if days <= 30:
                bucket_totals["1_to_30_days"] += sched.remaining_due
            elif days <= 60:
                bucket_totals["31_to_60_days"] += sched.remaining_due
            elif days <= 90:
                bucket_totals["61_to_90_days"] += sched.remaining_due
            else:
                bucket_totals["90_plus_days"] += sched.remaining_due

        serializer = OverdueScheduleRecoverySerializer(overdue_qs, many=True)

        return Response({
            "as_of_date": str(today),
            "total_delinquent_installments": overdue_qs.count(),
            "total_overdue_arrears": str(total_arrears),
            "aging_breakdown": {k: str(v) for k, v in bucket_totals.items()},
            "delinquent_schedules": serializer.data
        }, status=status.HTTP_200_OK)