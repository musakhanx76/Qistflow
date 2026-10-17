from django.urls import path
from rest_framework_simplejwt.views import TokenRefreshView
from .views import (
    CustomTokenObtainPairView,
    CustomerSearchView,
    RecordPaymentAPIView,
    CreateContractAPIView,
    EarlySettlementAPIView,
    OverdueRecoveryDashboardAPIView,
)

urlpatterns = [
    # Auth Endpoints
    path('auth/login/', CustomTokenObtainPairView.as_view(), name='token_obtain_pair'),
    path('auth/refresh/', TokenRefreshView.as_view(), name='token_refresh'),

    # Core Counter Endpoints
    path('customers/search/', CustomerSearchView.as_view(), name='api_customer_search'),
    path('payments/collect/', RecordPaymentAPIView.as_view(), name='api_payment_collect'),
    path('contracts/create/', CreateContractAPIView.as_view(), name='api_contract_create'),
    path('contracts/settle-early/', EarlySettlementAPIView.as_view(), name='api_contract_settle_early'),
    path('contracts/overdue/', OverdueRecoveryDashboardAPIView.as_view(), name='api_contracts_overdue'),
]