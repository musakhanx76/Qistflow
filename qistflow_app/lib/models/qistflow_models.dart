class UserSession {
  final int id;
  final String username;
  final String email;
  final int shopId;
  final String shopName;

  UserSession({
    required this.id,
    required this.username,
    required this.email,
    required this.shopId,
    required this.shopName,
  });

  factory UserSession.fromJson(Map<String, dynamic> json) {
    return UserSession(
      id: json['id'] ?? 0,
      username: (json['username'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      shopId: json['shop_id'] ?? 1,
      shopName: (json['shop_name'] ?? 'QistFlow Shop').toString(),
    );
  }
}

class ScheduleModel {
  final int id;
  final int installmentNumber;
  final String dueDate;
  final String expectedAmount;
  final String paidAmount;
  final String remainingDue;
  final String status;

  ScheduleModel({
    required this.id,
    required this.installmentNumber,
    required this.dueDate,
    required this.expectedAmount,
    required this.paidAmount,
    required this.remainingDue,
    required this.status,
  });

  factory ScheduleModel.fromJson(Map<String, dynamic> json) {
    return ScheduleModel(
      id: json['id'] ?? 0,
      installmentNumber: json['installment_number'] ?? 0,
      dueDate: (json['due_date'] ?? '').toString(),
      expectedAmount: (json['expected_amount'] ?? '0.00').toString(),
      paidAmount: (json['paid_amount'] ?? '0.00').toString(),
      remainingDue: (json['remaining_due'] ?? '0.00').toString(),
      status: (json['status'] ?? 'PENDING').toString(),
    );
  }
}

class ContractModel {
  final int id;
  final String contractNumber;
  final String productName;
  final String serialNumber;
  final int tenureMonths;
  final String productCashPrice;
  final String downPayment;
  final String totalInstallmentPrice;
  final String remainingBalance;
  final String status;
  final List<ScheduleModel> schedules;

  ContractModel({
    required this.id,
    required this.contractNumber,
    required this.productName,
    required this.serialNumber,
    required this.tenureMonths,
    required this.productCashPrice,
    required this.downPayment,
    required this.totalInstallmentPrice,
    required this.remainingBalance,
    required this.status,
    required this.schedules,
  });

  factory ContractModel.fromJson(Map<String, dynamic> json) {
    final rawSchedules = json['schedules'] as List<dynamic>? ?? [];
    return ContractModel(
      id: json['id'] ?? 0,
      contractNumber: (json['contract_number'] ?? '').toString(),
      productName: (json['product_name'] ?? 'Appliance').toString(),
      serialNumber: (json['serial_number'] ?? json['serialized_item'] ?? '').toString(),
      tenureMonths: json['tenure_months'] ?? 0,
      productCashPrice: (json['product_cash_price'] ?? '0.00').toString(),
      downPayment: (json['down_payment'] ?? '0.00').toString(),
      totalInstallmentPrice: (json['total_installment_price'] ?? '0.00').toString(),
      remainingBalance: (json['remaining_balance'] ?? '0.00').toString(),
      status: (json['status'] ?? 'ACTIVE').toString(),
      schedules: rawSchedules
          .map((e) => ScheduleModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class GuarantorModel {
  final int id;
  final String fullName;
  final String relationship;
  final String phone;
  final String nationalId;
  final String homeAddress;

  GuarantorModel({
    required this.id,
    required this.fullName,
    required this.relationship,
    required this.phone,
    required this.nationalId,
    required this.homeAddress,
  });

  factory GuarantorModel.fromJson(Map<String, dynamic> json) {
    return GuarantorModel(
      id: json['id'] ?? 0,
      fullName: (json['full_name'] ?? '').toString(),
      relationship: (json['relationship'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      nationalId: (json['national_id'] ?? '').toString(),
      homeAddress: (json['home_address'] ?? '').toString(),
    );
  }
}

class Customer360Model {
  final int id;
  final String customerId;
  final String fullName;
  final String phonePrimary;
  final String nationalId;
  final String homeAddress;
  final List<GuarantorModel> guarantors;
  final String totalActiveBalance;
  final int overdueSchedulesCount;
  final List<ContractModel> contracts;

  Customer360Model({
    required this.id,
    required this.customerId,
    required this.fullName,
    required this.phonePrimary,
    required this.nationalId,
    required this.homeAddress,
    required this.guarantors,
    required this.totalActiveBalance,
    required this.overdueSchedulesCount,
    required this.contracts,
  });

  factory Customer360Model.fromJson(Map<String, dynamic> json) {
    final rawContracts = json['contracts'] as List<dynamic>? ?? [];
    final parsedContracts = rawContracts
        .map((e) => ContractModel.fromJson(e as Map<String, dynamic>))
        .toList();

    final rawGuarantors = json['guarantors'] as List<dynamic>? ?? [];
    final parsedGuarantors = rawGuarantors
        .map((e) => GuarantorModel.fromJson(e as Map<String, dynamic>))
        .toList();

    // Calculate live sum from active/defaulted contracts so it never shows 0.00
    double computedActiveDebt = 0.0;
    for (final c in parsedContracts) {
      if (c.status != 'COMPLETED') {
        computedActiveDebt += double.tryParse(c.remainingBalance) ?? 0.0;
      }
    }

    final apiBalance = double.tryParse((json['total_active_balance'] ?? '').toString());
    final effectiveBalance = (apiBalance != null && apiBalance > 0)
        ? apiBalance.toStringAsFixed(2)
        : computedActiveDebt.toStringAsFixed(2);

    return Customer360Model(
      id: json['id'] ?? 0,
      customerId: (json['customer_id'] ?? '').toString(),
      fullName: (json['full_name'] ?? '').toString(),
      phonePrimary: (json['phone_primary'] ?? '').toString(),
      nationalId: (json['national_id'] ?? '').toString(),
      homeAddress: (json['home_address'] ?? '').toString(),
      guarantors: parsedGuarantors,
      totalActiveBalance: effectiveBalance,
      overdueSchedulesCount: json['overdue_schedules_count'] ?? 0,
      contracts: parsedContracts,
    );
  }
}

class DelinquentScheduleItem {
  final int id;
  final String contractNumber;
  final int installmentNumber;
  final String dueDate;
  final int daysOverdue;
  final String agingBucket;
  final String expectedAmount;
  final String paidAmount;
  final String remainingDue;
  final String status;
  final String customerName;
  final String customerIdCode;
  final String phonePrimary;
  final String homeAddress;
  final String productName;
  final String serialNumber;

  DelinquentScheduleItem({
    required this.id,
    required this.contractNumber,
    required this.installmentNumber,
    required this.dueDate,
    required this.daysOverdue,
    required this.agingBucket,
    required this.expectedAmount,
    required this.paidAmount,
    required this.remainingDue,
    required this.status,
    required this.customerName,
    required this.customerIdCode,
    required this.phonePrimary,
    required this.homeAddress,
    required this.productName,
    required this.serialNumber,
  });

  factory DelinquentScheduleItem.fromJson(Map<String, dynamic> json) {
    return DelinquentScheduleItem(
      id: json['id'] ?? 0,
      contractNumber: (json['contract_number'] ?? '').toString(),
      installmentNumber: json['installment_number'] ?? 0,
      dueDate: (json['due_date'] ?? '').toString(),
      daysOverdue: json['days_overdue'] ?? 0,
      agingBucket: (json['aging_bucket'] ?? '').toString(),
      expectedAmount: (json['expected_amount'] ?? '0.00').toString(),
      paidAmount: (json['paid_amount'] ?? '0.00').toString(),
      remainingDue: (json['remaining_due'] ?? '0.00').toString(),
      status: (json['status'] ?? 'OVERDUE').toString(),
      customerName: (json['customer_name'] ?? '').toString(),
      customerIdCode: (json['customer_id_code'] ?? '').toString(),
      phonePrimary: (json['phone_primary'] ?? '').toString(),
      homeAddress: (json['home_address'] ?? '').toString(),
      productName: (json['product_name'] ?? 'Appliance').toString(),
      serialNumber: (json['serial_number'] ?? '').toString(),
    );
  }
}

class OverdueDashboardResponse {
  final String asOfDate;
  final int totalDelinquentInstallments;
  final String totalOverdueArrears;
  final Map<String, String> agingBreakdown;
  final List<DelinquentScheduleItem> delinquentSchedules;

  OverdueDashboardResponse({
    required this.asOfDate,
    required this.totalDelinquentInstallments,
    required this.totalOverdueArrears,
    required this.agingBreakdown,
    required this.delinquentSchedules,
  });

  factory OverdueDashboardResponse.fromJson(Map<String, dynamic> json) {
    final rawBreakdown = json['aging_breakdown'] as Map<String, dynamic>? ?? {};
    final rawList = json['delinquent_schedules'] as List<dynamic>? ?? [];

    return OverdueDashboardResponse(
      asOfDate: (json['as_of_date'] ?? '').toString(),
      totalDelinquentInstallments: json['total_delinquent_installments'] ?? 0,
      totalOverdueArrears: (json['total_overdue_arrears'] ?? '0.00').toString(),
      agingBreakdown: rawBreakdown.map((k, v) => MapEntry(k, v.toString())),
      delinquentSchedules: rawList
          .map((e) => DelinquentScheduleItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class InventoryItemModel {
  final int id;
  final String serialNumber;
  final String status;
  final int productId;
  final String productName;
  final String cashPrice;

  InventoryItemModel({
    required this.id,
    required this.serialNumber,
    required this.status,
    required this.productId,
    required this.productName,
    required this.cashPrice,
  });

  factory InventoryItemModel.fromJson(Map<String, dynamic> json) {
    return InventoryItemModel(
      id: json['id'] ?? 0,
      serialNumber: (json['serial_number'] ?? '').toString(),
      status: (json['status'] ?? 'IN_STOCK').toString(),
      productId: json['product_id'] ?? 0,
      productName: (json['product_name'] ?? '').toString(),
      cashPrice: (json['cash_price'] ?? '0.00').toString(),
    );
  }
}