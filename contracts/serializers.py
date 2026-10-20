from decimal import Decimal
from datetime import date
from rest_framework import serializers
from .models import InstallmentContract, InstallmentSchedule, Payment
from catalog_customers.models import Customer, SerializedItem, Shop, Guarantor
from rest_framework_simplejwt.serializers import TokenObtainPairSerializer


class InstallmentScheduleSerializer(serializers.ModelSerializer):
    class Meta:
        model = InstallmentSchedule
        fields = [
            'id',
            'installment_number',
            'due_date',
            'expected_amount',
            'paid_amount',
            'remaining_due',
            'status',
        ]


class ContractOverviewSerializer(serializers.ModelSerializer):
    product_name = serializers.CharField(source='serialized_item.product.model_name', read_only=True)
    serial_number = serializers.CharField(source='serialized_item.serial_number', read_only=True)
    schedules = InstallmentScheduleSerializer(many=True, read_only=True)

    class Meta:
        model = InstallmentContract
        fields = [
            'id',
            'contract_number',
            'product_name',
            'serial_number',
            'start_date',
            'tenure_months',
            'monthly_installment',
            'total_financed_payable',
            'remaining_balance',
            'status',
            'schedules',
        ]

class GuarantorSerializer(serializers.ModelSerializer):
    class Meta:
        model = Guarantor
        fields = [
            'id',
            'full_name',
            'relationship',
            'phone',
            'national_id',
            'home_address',
        ]


class Customer360Serializer(serializers.ModelSerializer):
    contracts = ContractOverviewSerializer(many=True, read_only=True)
    guarantors = GuarantorSerializer(many=True, read_only=True)
    total_active_debt = serializers.SerializerMethodField()
    overdue_count = serializers.SerializerMethodField()

    class Meta:
        model = Customer
        fields = [
            'id',
            'customer_id',
            'full_name',
            'phone_primary',
            'national_id',
            'home_address',
            'total_active_debt',
            'overdue_count',
            'contracts',
            'guarantors',
        ]

    def get_total_active_debt(self, obj):
        return sum(c.remaining_balance for c in obj.contracts.filter(status='ACTIVE'))

    def get_overdue_count(self, obj):
        return InstallmentSchedule.objects.filter(
            contract__customer=obj,
            status='OVERDUE'
        ).count()


class CreateContractSerializer(serializers.Serializer):
    shop_id = serializers.IntegerField()
    customer_id = serializers.IntegerField()
    serialized_item_id = serializers.IntegerField()
    contract_number = serializers.CharField(max_length=50)
    tenure_months = serializers.IntegerField()
    product_cash_price = serializers.DecimalField(max_digits=12, decimal_places=2)
    down_payment = serializers.DecimalField(max_digits=12, decimal_places=2, default=Decimal('0.00'))
    markup_percentage = serializers.DecimalField(max_digits=5, decimal_places=2, default=Decimal('0.00'))


class CustomTokenObtainPairSerializer(TokenObtainPairSerializer):
    @classmethod
    def get_token(cls, user):
        token = super().get_token(user)

        # Custom claims embedded into the encrypted access token payload
        token['username'] = user.username
        token['is_staff'] = user.is_staff

        # Resolve the user's assigned shop (adapt to your user-shop relationship)
        # Assumes a relationship like user.profile.shop, user.shop, or Shop.objects.filter(owner=user)
        assigned_shop = getattr(user, 'shop', None) or getattr(getattr(user, 'profile', None), 'shop', None)
        if assigned_shop:
            token['shop_id'] = assigned_shop.id
            token['shop_name'] = assigned_shop.name
        else:
            # Fallback for superusers/testing
            token['shop_id'] = 1
            token['shop_name'] = "Default Shop"

        return token

    def validate(self, attrs):
        data = super().validate(attrs)

        # Append convenience metadata directly into the JSON login response body
        # so Flutter doesn't have to manually decode base64 JWT tokens on login
        user = self.user
        assigned_shop = getattr(user, 'shop', None) or getattr(getattr(user, 'profile', None), 'shop', None)

        data['user'] = {
            'id': user.id,
            'username': user.username,
            'email': user.email,
            'shop_id': assigned_shop.id if assigned_shop else 1,
            'shop_name': assigned_shop.name if assigned_shop else "Default Shop",
        }
        return data

class EarlySettlementSerializer(serializers.Serializer):
    contract_id = serializers.CharField(help_text="Database ID or Contract Number (e.g., '207')")
    cash_collected = serializers.DecimalField(max_digits=12, decimal_places=2)
    discount_amount = serializers.DecimalField(max_digits=12, decimal_places=2)
    manual_receipt_no = serializers.CharField(max_length=100)
    collector_notes = serializers.CharField(required=False, allow_blank=True, default="")


class OverdueScheduleRecoverySerializer(serializers.ModelSerializer):
    contract_number = serializers.CharField(source='contract.contract_number', read_only=True)
    customer_name = serializers.CharField(source='contract.customer.full_name', read_only=True)
    customer_id_code = serializers.CharField(source='contract.customer.customer_id', read_only=True)
    phone_primary = serializers.CharField(source='contract.customer.phone_primary', read_only=True)
    home_address = serializers.CharField(source='contract.customer.home_address', read_only=True)
    guarantors = GuarantorSerializer(source='contract.customer.guarantors', many=True, read_only=True)
    product_name = serializers.CharField(source='contract.serialized_item.product.__str__', read_only=True)
    serial_number = serializers.CharField(source='contract.serialized_item.serial_number', read_only=True)
    days_overdue = serializers.SerializerMethodField()
    aging_bucket = serializers.SerializerMethodField()

    class Meta:
        model = InstallmentSchedule
        fields = [
            'id',
            'contract_number',
            'installment_number',
            'due_date',
            'days_overdue',
            'aging_bucket',
            'expected_amount',
            'paid_amount',
            'remaining_due',
            'status',
            'customer_name',
            'customer_id_code',
            'phone_primary',
            'home_address',
            'guarantors',
            'product_name',
            'serial_number',
        ]
        
    def get_days_overdue(self, obj):
        if obj.due_date and obj.due_date < date.today():
            return (date.today() - obj.due_date).days
        return 0

    def get_aging_bucket(self, obj):
        days = self.get_days_overdue(obj)
        if days <= 0:
            return "Current"
        elif days <= 30:
            return "1-30 Days"
        elif days <= 60:
            return "31-60 Days"
        elif days <= 90:
            return "61-90 Days"
        return "90+ Days (Critical)"