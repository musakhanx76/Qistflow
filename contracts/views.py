from datetime import date
from decimal import Decimal
from django.db.models import Q, Sum
from django.db import transaction, IntegrityError
from django.core.exceptions import ValidationError
from rest_framework import status
from rest_framework.views import APIView
from rest_framework.response import Response
from rest_framework_simplejwt.views import TokenObtainPairView

from catalog_customers.models import Customer, Product, SerializedItem, Shop, Guarantor
from .models import InstallmentContract, InstallmentSchedule
from .services import PaymentService
from .serializers import (
    CustomTokenObtainPairSerializer,
    Customer360Serializer,
    CreateContractSerializer,
    ContractOverviewSerializer,
    EarlySettlementSerializer,
    GuarantorSerializer,
    OverdueScheduleRecoverySerializer,
)


class CustomTokenObtainPairView(TokenObtainPairView):
    serializer_class = CustomTokenObtainPairSerializer


class CustomerSearchView(APIView):
    """
    GET /api/v1/customers/search/?q=<query>
    - Pure digits (e.g., '48'): exact match on customer_id (Khata #) first.
    - Formatted CNIC (with dashes): matches national_id.
    - Text (e.g., 'Attique' or 'Khan'): searches full_name.
    """
    def get(self, request):
        query = request.query_params.get('q', '').strip()
        if not query:
            return Response(
                {"error": "Query parameter 'q' is required."},
                status=status.HTTP_400_BAD_REQUEST
            )

        user_shop_id = getattr(request.user, 'shop_id', 1)
        base_qs = Customer.objects.filter(shop_id=user_shop_id).prefetch_related(
            'guarantors',
            'contracts__schedules',
            'contracts__serialized_item__product'
        )

        if query.isdigit():
            # Khata # lookup: exact match only so '48' never matches '49' or phone digits
            customers = base_qs.filter(customer_id__iexact=query)
        elif '-' in query:
            # CNIC lookup
            customers = base_qs.filter(national_id__icontains=query)[:20]
        else:
            # Name lookup
            customers = base_qs.filter(full_name__icontains=query).order_by('full_name')[:20]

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

class CustomerListCreateAPIView(APIView):
    """
    GET  /api/v1/customers/ -> Lists all shop customers with their guarantors & contracts
    POST /api/v1/customers/ -> Registers a new customer and their Guarantor (Zamin)
    """
    def get(self, request):
        user_shop_id = getattr(request.user, 'shop_id', 1)
        customers = Customer.objects.filter(shop_id=user_shop_id).prefetch_related(
            'guarantors',
            'contracts__schedules',
            'contracts__serialized_item__product'
        ).order_by('-id')
        serializer = Customer360Serializer(customers, many=True)
        return Response(serializer.data, status=status.HTTP_200_OK)

    @transaction.atomic
    def post(self, request):
        user_shop_id = getattr(request.user, 'shop_id', 1)
        shop = Shop.objects.filter(id=user_shop_id).first() or Shop.objects.first()

        customer_id = str(request.data.get('customer_id', '')).strip()
        full_name = str(request.data.get('full_name', '')).strip()
        phone_primary = str(request.data.get('phone_primary', '')).strip()
        national_id = str(request.data.get('national_id', '')).strip()
        home_address = str(request.data.get('home_address', '')).strip()

        # Guarantor model fields
        g_name = str(request.data.get('guarantor_name', '')).strip()
        g_relation = str(request.data.get('guarantor_relationship', '')).strip()
        g_phone = str(request.data.get('guarantor_phone', '')).strip()
        g_cnic = str(request.data.get('guarantor_cnic', '')).strip()
        g_address = str(request.data.get('guarantor_address', '')).strip()

        if not all([customer_id, full_name, phone_primary, national_id]):
            return Response(
                {"error": "Customer Code, Full Name, Phone, and CNIC are required."},
                status=status.HTTP_400_BAD_REQUEST
            )

        if Customer.objects.filter(shop=shop, customer_id=customer_id).exists():
            return Response(
                {"error": f"Customer Code '{customer_id}' already exists in your shop."},
                status=status.HTTP_400_BAD_REQUEST
            )

        try:
            customer = Customer(
                shop=shop,
                customer_id=customer_id,
                full_name=full_name,
                phone_primary=phone_primary,
                national_id=national_id,
                home_address=home_address,
            )
            customer.full_clean()
            customer.save()

            # If guarantor details are provided, validate & create in Guarantor table
            if g_name:
                if not all([g_relation, g_phone, g_cnic, g_address]):
                    raise ValidationError(
                        "When adding a Guarantor, their Name, Relationship, Phone, CNIC (XXXXX-XXXXXXX-X), and Address are all required."
                    )
                guarantor = Guarantor(
                    customer=customer,
                    full_name=g_name,
                    relationship=g_relation,
                    phone=g_phone,
                    national_id=g_cnic,
                    home_address=g_address,
                )
                guarantor.full_clean()  # Enforces your XXXXX-XXXXXXX-X RegexValidator!
                guarantor.save()

        except ValidationError as e:
            msg = e.message_dict if hasattr(e, 'message_dict') else (e.message if hasattr(e, 'message') else str(e))
            return Response({"error": msg}, status=status.HTTP_400_BAD_REQUEST)
        except Exception as e:
            return Response({"error": str(e)}, status=status.HTTP_400_BAD_REQUEST)

        return Response(Customer360Serializer(customer).data, status=status.HTTP_201_CREATED)


class InventoryListCreateAPIView(APIView):
    """
    GET  /api/v1/inventory/ -> Lists all serialized units (IN_STOCK, ALLOCATED, SETTLED)
    POST /api/v1/inventory/ -> Adds a product & new IN_STOCK serialized unit
    """
    def get(self, request):
        user_shop_id = getattr(request.user, 'shop_id', 1)
        status_filter = request.query_params.get('status')

        items = SerializedItem.objects.filter(
            product__shop_id=user_shop_id
        ).select_related('product').order_by('-id')

        if status_filter:
            items = items.filter(status=status_filter)

        data = []
        for item in items:
            product = item.product
            product_display = (
                getattr(product, 'name', None)
                or getattr(product, 'model_name', None)
                or getattr(product, 'product_name', None)
                or getattr(product, 'title', None)
                or getattr(product, 'model_number', None)
                or str(product)
            )
            cash_price = (
                getattr(product, 'cash_price', None)
                or getattr(product, 'base_cash_price', None)
                or getattr(product, 'base_price', None)
                or getattr(product, 'price', None)
                or Decimal('0.00')
            )
            data.append({
                "id": item.id,
                "serial_number": item.serial_number,
                "status": item.status,
                "product_id": product.id,
                "product_name": str(product_display),
                "brand": str(getattr(product, 'brand', '') or ''),
                "cash_price": str(cash_price),
            })

        return Response(data, status=status.HTTP_200_OK)

    def post(self, request):
        user_shop_id = getattr(request.user, 'shop_id', 1)
        shop = Shop.objects.filter(id=user_shop_id).first() or Shop.objects.first()

        product_name = str(request.data.get('product_name', '')).strip()
        serial_number = str(request.data.get('serial_number', '')).strip()
        brand = str(request.data.get('brand', 'Generic')).strip()
        cash_price_raw = request.data.get('cash_price', '0.00')

        if not all([product_name, serial_number]):
            return Response(
                {"error": "Appliance Name and Serial Number are required."},
                status=status.HTTP_400_BAD_REQUEST
            )

        if SerializedItem.objects.filter(serial_number=serial_number).exists():
            return Response(
                {"error": f"Serial Number '{serial_number}' already exists in inventory."},
                status=status.HTTP_400_BAD_REQUEST
            )

        try:
            cash_price = Decimal(str(cash_price_raw or '0.00'))
        except Exception:
            cash_price = Decimal('0.00')

        try:
            with transaction.atomic():
                product_fields = {f.name: f for f in Product._meta.concrete_fields if not f.primary_key}
                lookup_kwargs = {}
                if 'shop' in product_fields:
                    lookup_kwargs['shop'] = shop

                # Match existing product by its primary text identifier
                name_field_used = None
                for candidate in ['name', 'model_name', 'product_name', 'title', 'model_number', 'sku']:
                    if candidate in product_fields:
                        lookup_kwargs[candidate] = product_name
                        name_field_used = candidate
                        break

                defaults = {}
                for fname, field in product_fields.items():
                    if fname in lookup_kwargs:
                        continue
                    internal_type = field.get_internal_type()
                    if internal_type == 'DecimalField':
                        defaults[fname] = cash_price
                    elif internal_type in ('IntegerField', 'PositiveIntegerField', 'PositiveSmallIntegerField'):
                        defaults[fname] = 0
                    elif internal_type == 'BooleanField':
                        defaults[fname] = True
                    elif internal_type == 'CharField':
                        if 'brand' in fname:
                            defaults[fname] = brand
                        elif 'category' in fname:
                            defaults[fname] = 'Appliances'
                        elif 'sku' in fname or 'code' in fname or 'model' in fname:
                            defaults[fname] = f"{product_name}-{serial_number}"[:50]
                        else:
                            defaults[fname] = product_name

                product, created = Product.objects.get_or_create(
                    **lookup_kwargs,
                    defaults=defaults
                )

                # Update price field on existing product if provided
                if not created and cash_price > Decimal('0.00'):
                    for fname, field in product_fields.items():
                        if field.get_internal_type() == 'DecimalField':
                            setattr(product, fname, cash_price)
                    product.save()

                item_kwargs = {
                    'product': product,
                    'serial_number': serial_number,
                    'status': 'IN_STOCK',
                }
                item_field_names = {f.name for f in SerializedItem._meta.concrete_fields}
                if 'shop' in item_field_names:
                    item_kwargs['shop'] = shop

                item = SerializedItem.objects.create(**item_kwargs)

        except IntegrityError as e:
            return Response(
                {"error": f"Database constraint error: {str(e)}"},
                status=status.HTTP_400_BAD_REQUEST
            )
        except Exception as e:
            return Response(
                {"error": str(e)},
                status=status.HTTP_400_BAD_REQUEST
            )

        return Response({
            "id": item.id,
            "serial_number": item.serial_number,
            "status": item.status,
            "product_id": product.id,
            "product_name": str(product),
            "cash_price": str(cash_price),
        }, status=status.HTTP_201_CREATED)

class AddGuarantorAPIView(APIView):
    """
    POST /api/v1/customers/add-guarantor/
    Allows adding a Guarantor (Zamin) to an existing customer from the Flutter counter.
    """
    @transaction.atomic
    def post(self, request):
        user_shop_id = getattr(request.user, 'shop_id', 1)
        customer_code = str(request.data.get('customer_id', '')).strip()

        customer = Customer.objects.filter(shop_id=user_shop_id, customer_id=customer_code).first()
        if not customer:
            return Response({"error": f"Customer '{customer_code}' not found."}, status=status.HTTP_404_NOT_FOUND)

        full_name = str(request.data.get('full_name', '')).strip()
        relationship = str(request.data.get('relationship', '')).strip()
        phone = str(request.data.get('phone', '')).strip()
        national_id = str(request.data.get('national_id', '')).strip()
        home_address = str(request.data.get('home_address', '')).strip()

        if not all([full_name, relationship, phone, national_id, home_address]):
            return Response(
                {"error": "All Guarantor fields (Name, Relationship, Phone, CNIC, and Address) are required."},
                status=status.HTTP_400_BAD_REQUEST
            )

        try:
            guarantor = Guarantor(
                customer=customer,
                full_name=full_name,
                relationship=relationship,
                phone=phone,
                national_id=national_id,
                home_address=home_address,
            )
            guarantor.full_clean()
            guarantor.save()
        except ValidationError as e:
            msg = e.message_dict if hasattr(e, 'message_dict') else str(e)
            return Response({"error": msg}, status=status.HTTP_400_BAD_REQUEST)

        return Response(GuarantorSerializer(guarantor).data, status=status.HTTP_201_CREATED)