import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../models/qistflow_models.dart';
import 'login_screen.dart';

class CounterDashboardScreen extends StatefulWidget {
  const CounterDashboardScreen({super.key});

  @override
  State<CounterDashboardScreen> createState() => _CounterDashboardScreenState();
}

class _CounterDashboardScreenState extends State<CounterDashboardScreen> {
  int _selectedIndex = 0;
  Customer360Model? _expandedLedgerCustomer;

  Future<void> _showAddGuarantorDialog(Customer360Model customer) async {
    final gNameCtrl = TextEditingController();
    final gRelationCtrl = TextEditingController();
    final gPhoneCtrl = TextEditingController();
    final gCnicCtrl = TextEditingController();
    final gAddressCtrl = TextEditingController();
    String? modalError;
    bool submitting = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Add Guarantor (Zamin) for ${customer.fullName}'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (modalError != null)
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 12),
                      color: Colors.red.shade50,
                      child: Text(modalError!, style: TextStyle(color: Colors.red.shade800, fontSize: 13)),
                    ),
                  TextField(
                    controller: gNameCtrl,
                    decoration: const InputDecoration(labelText: 'Guarantor Full Name', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: gRelationCtrl,
                    decoration: const InputDecoration(labelText: 'Relationship (e.g. Brother, Uncle, Neighbor)', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: gPhoneCtrl,
                    decoration: const InputDecoration(labelText: 'Guarantor Phone Number', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: gCnicCtrl,
                    decoration: const InputDecoration(labelText: 'Guarantor CNIC (XXXXX-XXXXXXX-X)', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: gAddressCtrl,
                    decoration: const InputDecoration(labelText: 'Guarantor Home / Shop Address', border: OutlineInputBorder()),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F4C81), foregroundColor: Colors.white),
              onPressed: submitting
                  ? null
                  : () async {
                      setModalState(() {
                        submitting = true;
                        modalError = null;
                      });
                      try {
                        await ApiClient.instance.addGuarantor(
                          customerId: customer.customerId,
                          fullName: gNameCtrl.text.trim(),
                          relationship: gRelationCtrl.text.trim(),
                          phone: gPhoneCtrl.text.trim(),
                          nationalId: gCnicCtrl.text.trim(),
                          homeAddress: gAddressCtrl.text.trim(),
                        );
                        if (!mounted) return;
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Guarantor added for ${customer.fullName}!'),
                            backgroundColor: Colors.green.shade800,
                          ),
                        );
                        _runCustomerSearch();
                        _loadCustomersDirectory();
                      } catch (e) {
                        setModalState(() {
                          modalError = ApiClient.extractErrorMessage(e);
                          submitting = false;
                        });
                      }
                    },
              child: const Text('Save Guarantor'),
            ),
          ],
        ),
      ),
    );
  }
 // Tab 0: Customer 360 Search State (Starts clean until cashier searches!)
  final _searchController = TextEditingController();
  List<Customer360Model> _customers = [];
  bool _searching = false;
  bool _hasSearched = false;
  String? _searchError;

  // Tab 1: All Customers Directory State
  List<Customer360Model> _allCustomers = [];
  bool _loadingCustomers = false;

  // Tab 2: Inventory State
  List<InventoryItemModel> _inventoryItems = [];
  bool _loadingInventory = false;

  // Tab 3: New Contract Form State
  String? _selectedCustomerCode;
  String? _selectedSerialNumber;
  final _contractNoCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _downPaymentCtrl = TextEditingController();
  final _tenureCtrl = TextEditingController(text: '6');
  final _markupCtrl = TextEditingController(text: '20.00');

  // Tab 4: Overdue Dashboard State
  OverdueDashboardResponse? _overdueData;
  bool _loadingOverdue = false;

  @override
  void initState() {
    super.initState();
    _refreshCommandCenter();
  }

  Future<void> _refreshCommandCenter() async {
    await Future.wait([
      _loadCustomersDirectory(),
      _loadInventory(),
      _loadOverdueDashboard(),
    ]);
  }

  Future<void> _loadNewContractData() async {
    await Future.wait([
      if (_allCustomers.isEmpty) _loadCustomersDirectory(),
      if (_inventoryItems.isEmpty) _loadInventory(),
    ]);
  }

  Future<void> _runCustomerSearch() async {
    final q = _searchController.text.trim();
    if (q.isEmpty) {
      setState(() {
        _customers = [];
        _hasSearched = false;
        _searchError = null;
      });
      return;
    }
    setState(() {
      _searching = true;
      _hasSearched = true;
      _searchError = null;
    });
    try {
      final results = await ApiClient.instance.searchCustomers(q);
      setState(() => _customers = results);
    } catch (e) {
      setState(() => _searchError = ApiClient.extractErrorMessage(e));
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _loadCustomersDirectory() async {
    setState(() => _loadingCustomers = true);
    try {
      final list = await ApiClient.instance.fetchAllCustomers();
      setState(() => _allCustomers = list);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ApiClient.extractErrorMessage(e)), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _loadingCustomers = false);
    }
  }

  Future<void> _loadInventory() async {
    setState(() => _loadingInventory = true);
    try {
      final items = await ApiClient.instance.fetchInventory();
      setState(() => _inventoryItems = items);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ApiClient.extractErrorMessage(e)), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _loadingInventory = false);
    }
  }

  Future<void> _loadOverdueDashboard() async {
    setState(() => _loadingOverdue = true);
    try {
      final data = await ApiClient.instance.fetchOverdueDashboard();
      setState(() => _overdueData = data);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ApiClient.extractErrorMessage(e)), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _loadingOverdue = false);
    }
  }

  Future<String?> _showAddCustomerDialog() async {
    final codeCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final cnicCtrl = TextEditingController();
    final addressCtrl = TextEditingController();

    // Guarantor (Zamin) Controllers matching catalog_customers.Guarantor model
    final gNameCtrl = TextEditingController();
    final gRelationCtrl = TextEditingController();
    final gPhoneCtrl = TextEditingController();
    final gCnicCtrl = TextEditingController();
    final gAddressCtrl = TextEditingController();

    String? modalError;
    bool submitting = false;

    final createdCode = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Register New Customer & Guarantor'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (modalError != null)
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 12),
                      color: Colors.red.shade50,
                      child: Text(
                        modalError!,
                        style: TextStyle(color: Colors.red.shade800, fontSize: 13),
                      ),
                    ),
                  const Text(
                    '1. Customer Details',
                    style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F4C81)),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: codeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Customer Code / Khata # (e.g. 47)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Full Name (e.g. Ahmed Ali)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: phoneCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Phone Number (e.g. +923001234567)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: cnicCtrl,
                    decoration: const InputDecoration(
                      labelText: 'CNIC Number (e.g. 37405-1234567-1)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: addressCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Home / Shop Address',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const Divider(height: 28),
                  const Text(
                    '2. Guarantor (Zamin) Details',
                    style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F4C81)),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: gNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Guarantor Full Name',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: gRelationCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Relationship (e.g. Brother)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: gPhoneCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Guarantor Phone',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: gCnicCtrl,
                          decoration: const InputDecoration(
                            labelText: 'CNIC (XXXXX-XXXXXXX-X)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: gAddressCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Guarantor Home / Shop Address',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F4C81),
                foregroundColor: Colors.white,
              ),
              onPressed: submitting
                  ? null
                  : () async {
                      setModalState(() {
                        submitting = true;
                        modalError = null;
                      });
                      try {
                        final created = await ApiClient.instance.createCustomer(
                          customerId: codeCtrl.text.trim(),
                          fullName: nameCtrl.text.trim(),
                          phonePrimary: phoneCtrl.text.trim(),
                          nationalId: cnicCtrl.text.trim(),
                          homeAddress: addressCtrl.text.trim(),
                          guarantorName: gNameCtrl.text.trim(),
                          guarantorRelationship: gRelationCtrl.text.trim(),
                          guarantorPhone: gPhoneCtrl.text.trim(),
                          guarantorCnic: gCnicCtrl.text.trim(),
                          guarantorAddress: gAddressCtrl.text.trim(),
                        );
                        if (!mounted) return;
                        Navigator.pop(ctx, created.customerId.toString());
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Customer ${created.fullName} (Code: ${created.customerId}) added!',
                            ),
                            backgroundColor: Colors.green.shade800,
                          ),
                        );
                        _loadCustomersDirectory();
                      } catch (e) {
                        setModalState(() {
                          modalError = ApiClient.extractErrorMessage(e);
                          submitting = false;
                        });
                      }
                    },
              child: const Text('Save Customer'),
            ),
          ],
        ),
      ),
    );

    return createdCode;
  }

  
  Future<void> _showAddInventoryDialog() async {
    final productCtrl = TextEditingController();
    final serialCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    String? modalError;
    bool submitting = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Add New Appliance to Stock'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                if (modalError != null)
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 12),
                    color: Colors.red.shade50,
                    child: Text(modalError!, style: TextStyle(color: Colors.red.shade800, fontSize: 13)),
                  ),
                TextField(
                  controller: productCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Appliance / Product Name (e.g. Haier Inverter AC 1.5T)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: serialCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Unique Serial Number / IMEI (e.g. 667)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: priceCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Standard Cash Price (Rs.)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
           ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F4C81), foregroundColor: Colors.white),
              onPressed: submitting
                  ? null
                  : () async {
                      setModalState(() {
                        submitting = true;
                        modalError = null;
                      });
                      try {
                        final item = await ApiClient.instance.addInventoryItem(
                          productName: productCtrl.text.trim(),
                          serialNumber: serialCtrl.text.trim(),
                          cashPrice: priceCtrl.text.trim(),
                        );
                        if (!mounted) return;
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Added ${item.productName} (Serial #${item.serialNumber}) as IN_STOCK!'),
                            backgroundColor: Colors.green.shade800,
                          ),
                        );
                        _loadInventory();
                      } catch (e) {
                        setModalState(() {
                          modalError = ApiClient.extractErrorMessage(e);
                          submitting = false;
                        });
                      }
                    },
              child: const Text('Add to IN_STOCK'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showCollectPaymentDialog(ContractModel contract) async {
    final amountCtrl = TextEditingController();
    final slipCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String? modalError;
    bool submitting = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Collect Cash — Contract #${contract.contractNumber}'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Remaining Balance: Rs. ${contract.remainingBalance}',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F4C81)),
                ),
                const SizedBox(height: 16),
                if (modalError != null)
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(modalError!, style: TextStyle(color: Colors.red.shade800, fontSize: 13)),
                  ),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Cash Received (Rs.)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: slipCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Paper Receipt Slip # (e.g. SLIP-002)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Collector Notes (Optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green.shade700,
                foregroundColor: Colors.white,
              ),
              onPressed: submitting
                  ? null
                  : () async {
                      setModalState(() {
                        submitting = true;
                        modalError = null;
                      });
                      try {
                        final res = await ApiClient.instance.collectPayment(
                          contractId: contract.contractNumber,
                          amount: amountCtrl.text.trim(),
                          manualReceiptNo: slipCtrl.text.trim(),
                          notes: notesCtrl.text.trim(),
                        );
                        if (!mounted) return;
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              '${res['message']} New Balance: Rs. ${res['contract_remaining_balance']}',
                            ),
                            backgroundColor: Colors.green.shade800,
                          ),
                        );
                        _runCustomerSearch();
                      } catch (e) {
                        setModalState(() {
                          modalError = ApiClient.extractErrorMessage(e);
                          submitting = false;
                        });
                      }
                    },
              child: submitting
                  ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Post FIFO Payment'),
            ),
          ],
        ),
      ),
    );
  }

 Future<void> _showEarlySettlementDialog(ContractModel contract) async {
    final remaining = double.tryParse(contract.remainingBalance.toString()) ?? 0.0;
    final cashCtrl = TextEditingController(text: remaining.toStringAsFixed(2));
    final discountCtrl = TextEditingController(text: '0.00');
    final slipCtrl = TextEditingController();

    double? selectedPct;
    bool syncLock = false;
    String? modalError;
    bool submitting = false;

    String fmt(double v) => v.toStringAsFixed(2);

    void applyPercent(double pct, StateSetter setModalState) {
      syncLock = true;
      final discount = remaining * (pct / 100.0);
      final netCash = (remaining - discount).clamp(0.0, remaining);
      discountCtrl.text = fmt(discount);
      cashCtrl.text = fmt(netCash);
      selectedPct = pct;
      modalError = null;
      syncLock = false;
      setModalState(() {});
    }

    void onCashChanged(String raw, StateSetter setModalState) {
      if (syncLock) return;
      final trimmed = raw.trim();
      final cash = double.tryParse(trimmed);
      if (trimmed.isEmpty || cash == null) {
        syncLock = true;
        discountCtrl.text = '';
        selectedPct = null;
        syncLock = false;
        setModalState(() {});
        return;
      }
      syncLock = true;
      final discount = (remaining - cash).clamp(0.0, remaining);
      discountCtrl.text = fmt(discount);
      selectedPct = remaining > 0 ? (discount / remaining) * 100.0 : null;
      syncLock = false;
      setModalState(() {});
    }

    void onDiscountChanged(String raw, StateSetter setModalState) {
      if (syncLock) return;
      final trimmed = raw.trim();
      final discount = double.tryParse(trimmed);
      if (trimmed.isEmpty || discount == null) {
        syncLock = true;
        cashCtrl.text = '';
        selectedPct = null;
        syncLock = false;
        setModalState(() {});
        return;
      }
      syncLock = true;
      final cash = (remaining - discount).clamp(0.0, remaining);
      cashCtrl.text = fmt(cash);
      selectedPct = remaining > 0 ? (discount / remaining) * 100.0 : null;
      syncLock = false;
      setModalState(() {});
    }

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final cash = double.tryParse(cashCtrl.text.trim());
          final discount = double.tryParse(discountCtrl.text.trim());
          final hasBoth = cash != null && discount != null;
          final variance = hasBoth ? remaining - (cash + discount) : remaining;
          final isBalanced = hasBoth && variance.abs() < 0.01 && cash >= 0 && discount >= 0;
          final impliedPct = (remaining > 0 && discount != null) ? (discount / remaining) * 100.0 : 0.0;

          return AlertDialog(
            title: Text('Early Settlement — Contract #${contract.contractNumber}'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF4F6F9),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Remaining Balance', style: TextStyle(color: Colors.blueGrey)),
                          Text(
                            'Rs. ${fmt(remaining)}',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Quick Discount % (overwrites Cash & Write-Off)',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.blueGrey),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [5.0, 10.0, 15.0, 20.0].map((pct) {
                        final active = selectedPct != null && (selectedPct! - pct).abs() < 0.05;
                        return ChoiceChip(
                          label: Text('${pct.toStringAsFixed(0)}%'),
                          selected: active,
                          onSelected: (_) => applyPercent(pct, setModalState),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: isBalanced ? Colors.teal.shade50 : Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isBalanced ? Colors.teal.shade200 : Colors.orange.shade200,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            !hasBoth
                                ? 'Enter Net Cash or pick a % chip'
                                : isBalanced
                                    ? 'Balanced (Rs. 0.00 variance)'
                                    : variance > 0
                                        ? 'Short by Rs. ${fmt(variance)}'
                                        : 'Over by Rs. ${fmt(variance.abs())}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isBalanced ? Colors.teal.shade900 : Colors.orange.shade900,
                            ),
                          ),
                          Text(
                            hasBoth ? 'Discount: ${impliedPct.toStringAsFixed(1)}%' : 'Discount: —',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (modalError != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(modalError!, style: TextStyle(color: Colors.red.shade800, fontSize: 13)),
                      ),
                    TextField(
                      controller: cashCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (v) => onCashChanged(v, setModalState),
                      decoration: const InputDecoration(
                        labelText: 'Net Cash Collected (Rs.)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: discountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (v) => onDiscountChanged(v, setModalState),
                      decoration: const InputDecoration(
                        labelText: 'Markup Discount Write-Off (Rs.)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: slipCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Paper Receipt Slip #',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: (!isBalanced || submitting)
                    ? null
                    : () async {
                        setModalState(() {
                          submitting = true;
                          modalError = null;
                        });
                        try {
                          final res = await ApiClient.instance.settleContractEarly(
                            contractId: contract.contractNumber,
                            cashCollected: fmt(cash),
                            discountAmount: fmt(discount),
                            manualReceiptNo: slipCtrl.text.trim(),
                          );
                          if (!mounted) return;
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('${res['message']} (Item: ${res['serialized_item_status']})'),
                              backgroundColor: Colors.teal.shade800,
                            ),
                          );
                          _runCustomerSearch();
                          _refreshCommandCenter();
                        } catch (e) {
                          setModalState(() {
                            modalError = ApiClient.extractErrorMessage(e);
                            submitting = false;
                          });
                        }
                      },
                child: const Text('Settle & Transfer Ownership'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ApiClient.instance.currentUser;
    final shopName = user?.shopName ?? 'Default Shop';
    final username = user?.username ?? 'Cashier';

    final navItems = [
      (icon: Icons.dashboard_outlined, activeIcon: Icons.dashboard, label: 'Command Center'),
      (icon: Icons.people_outline, activeIcon: Icons.people, label: 'Customers'),
      (icon: Icons.inventory_2_outlined, activeIcon: Icons.inventory_2, label: 'Inventory'),
      (icon: Icons.add_circle_outline, activeIcon: Icons.add_circle, label: 'New Contract'),
      (icon: Icons.warning_amber_outlined, activeIcon: Icons.warning_amber, label: 'Recovery Desk'),
    ];

    final pageTitles = [
      'Counter Command Center',
      'Customers Directory',
      'Serialized Inventory',
      'New Installment Contract',
      'Overdue Recovery Desk',
    ];

    return Scaffold(
      body: Row(
        children: [
          // Persistent Left Sidebar Rail
          Container(
            width: 224,
            decoration: const BoxDecoration(
              color: Color(0xFF0F2942),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Brand Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 16, 18),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.storefront, color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'QistFlow ERP',
                              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            Text(
                              shopName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.white12, height: 1),
                const SizedBox(height: 12),
                // Navigation Links
                ...List.generate(navItems.length, (i) {
                  final item = navItems[i];
                  final selected = _selectedIndex == i;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        setState(() => _selectedIndex = i);
                        if (i == 0) _refreshCommandCenter();
                        if (i == 1 && _allCustomers.isEmpty) _loadCustomersDirectory();
                        if (i == 2 && _inventoryItems.isEmpty) _loadInventory();
                        if (i == 3 && (_allCustomers.isEmpty || _inventoryItems.isEmpty)) {
                          _loadNewContractData();
                        }
                        if (i == 4 && _overdueData == null) _loadOverdueDashboard();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                        decoration: BoxDecoration(
                          color: selected ? const Color(0xFF1D4E7A) : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              selected ? item.activeIcon : item.icon,
                              color: selected ? Colors.white : Colors.white70,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                item.label,
                                style: TextStyle(
                                  color: selected ? Colors.white : Colors.white70,
                                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
                const Spacer(),
                const Divider(color: Colors.white12, height: 1),
                // Cashier Footer & Logout
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        radius: 16,
                        backgroundColor: Colors.white24,
                        child: Icon(Icons.person, color: Colors.white, size: 18),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              username,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                            const Text('Counter Active', style: TextStyle(color: Colors.greenAccent, fontSize: 11)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Sign Out',
                        icon: const Icon(Icons.logout, color: Colors.white70, size: 20),
                        onPressed: () async {
                          await ApiClient.instance.logout();
                          if (!mounted) return;
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(builder: (_) => const LoginScreen()),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Main Workspace Area
          Expanded(
            child: Column(
              children: [
                // Top Command Bar
                Container(
                  height: 64,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
                  ),
                  child: Row(
                    children: [
                      Text(
                        pageTitles[_selectedIndex],
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F2942)),
                      ),
                      const Spacer(),
                      OutlinedButton.icon(
                        onPressed: _refreshCommandCenter,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Sync'),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F4C81),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => setState(() => _selectedIndex = 3),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('New Contract'),
                      ),
                    ],
                  ),
                ),
                // Active Screen Content
                Expanded(
                  child: IndexedStack(
                    index: _selectedIndex,
                    children: [
                     _buildCustomer360Tab(),     // 0: Command Center (Search + Overview)
                     _buildCustomersDirectoryTab(),  // 1: Customers (use your actual method name)
                     _buildInventoryTab(),        // 2: Inventory (Serialized stock table)
                     _buildNewContractTab(),      // 3: New Contract (Form + quote calculator)
                    _buildOverdueRecoveryTab(),     // 4: Recovery Desk (Aging buckets + Tariq Meh
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
  Widget _buildCommandCenterOverview() {
    double totalReceivables = 0;
    int missingZaminCount = 0;
    for (final c in _allCustomers) {
      totalReceivables += double.tryParse(c.totalActiveBalance) ?? 0;
      if (c.guarantors.isEmpty) missingZaminCount++;
    }

    final inStockItems = _inventoryItems.where((i) => i.status == 'IN_STOCK').toList();
    final overdueCount = _overdueData?.totalDelinquentInstallments ?? 0;
    final overdueTotal = _overdueData?.totalOverdueArrears ?? '0.00';

    Widget kpiCard(String title, String value, String subtitle, IconData icon, Color accent) {
      return Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: accent.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: accent, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontSize: 12, color: Colors.blueGrey, fontWeight: FontWeight.w500)),
                      const SizedBox(height: 2),
                      Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // KPI Row
          Row(
            children: [
              kpiCard(
                'Active Receivables',
                'Rs. ${totalReceivables.toStringAsFixed(0)}',
                '${_allCustomers.length} total customers',
                Icons.account_balance_wallet_outlined,
                const Color(0xFF0F4C81),
              ),
              const SizedBox(width: 14),
              kpiCard(
                'Total Overdue',
                'Rs. $overdueTotal',
                '$overdueCount unpaid installments',
                Icons.warning_amber_rounded,
                Colors.red.shade700,
              ),
              const SizedBox(width: 14),
              kpiCard(
                'In-Stock Units',
                '${inStockItems.length}',
                '${_inventoryItems.length} total serialized',
                Icons.inventory_2_outlined,
                Colors.teal.shade700,
              ),
              const SizedBox(width: 14),
              kpiCard(
                'Missing Zamin',
                '$missingZaminCount',
                'Customers need guarantor',
                Icons.verified_user_outlined,
                missingZaminCount > 0 ? Colors.orange.shade800 : Colors.green.shade700,
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Quick Actions + Recovery Pulse
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Urgent Overdue Snapshot', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                            TextButton(
                              onPressed: () => setState(() => _selectedIndex = 4),
                              child: const Text('Open Recovery Desk →'),
                            ),
                          ],
                        ),
                        const Divider(height: 16),
                        if (_loadingOverdue)
                          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
                        else if (_overdueData == null || _overdueData!.delinquentSchedules.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Text('No overdue installments right now. Shop recovery is clean.', style: TextStyle(color: Colors.grey)),
                          )
                        else
                          ..._overdueData!.delinquentSchedules.take(5).map((d) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: CircleAvatar(
                                  backgroundColor: Colors.red.shade50,
                                  child: Icon(Icons.priority_high, color: Colors.red.shade700, size: 18),
                                ),
                                title: Text(
                                  '${d.customerName} (${d.customerIdCode})',
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                                ),
                                subtitle: Text(
                                  'Due: ${d.dueDate} • ${d.daysOverdue} days overdue',
                                   style: const TextStyle(fontSize: 12),
                                ),
                                trailing: Text(
                                   'Rs. ${d.remainingDue}',
                                    style: TextStyle(color: Colors.red.shade800, fontWeight: FontWeight.bold),
                                ),
                                     onTap: () {
                                      _searchController.text = d.customerIdCode;
                                      _runCustomerSearch();
                                },
                              )),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 2,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('Counter Quick Actions', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                        const Divider(height: 16),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F4C81), foregroundColor: Colors.white),
                          onPressed: () => setState(() => _selectedIndex = 3),
                          icon: const Icon(Icons.receipt_long, size: 18),
                          label: const Text('Create Installment Contract'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () => setState(() => _selectedIndex = 1),
                          icon: const Icon(Icons.person_add_alt_1, size: 18),
                          label: const Text('Open Customer Directory'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () => setState(() => _selectedIndex = 2),
                          icon: const Icon(Icons.qr_code_2, size: 18),
                          label: const Text('Manage Serialized Stock'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCustomersDirectoryTab() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Registered Shop Customers',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F4C81),
                  foregroundColor: Colors.white,
                ),
                onPressed: _showAddCustomerDialog,
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('+ Register Customer'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_loadingCustomers) const LinearProgressIndicator(),
          Expanded(
            child: _allCustomers.isEmpty && !_loadingCustomers
                ? const Center(child: Text('No customers registered yet. Click "+ Register Customer" above.'))
                : ListView.builder(
                    itemCount: _allCustomers.length,
                    itemBuilder: (ctx, i) {
                      final c = _allCustomers[i];
                      return Card(
    
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: const Color(0xFF0F4C81),
                            foregroundColor: Colors.white,
                            child: Text(c.customerId),
                          ),
                          title: Text('${c.fullName} (Code: ${c.customerId})', style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Phone: ${c.phonePrimary}  |  CNIC: ${c.nationalId}\nAddress: ${c.homeAddress}'),
                              if (c.guarantors.isNotEmpty)
                                ...c.guarantors.map(
                                  (g) => Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      'Guarantor (${g.relationship}): ${g.fullName} (${g.phone}) — CNIC: ${g.nationalId}',
                                      style: TextStyle(
                                        color: Colors.teal.shade800,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          isThreeLine: true,
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text('Active Debt: Rs. ${c.totalActiveBalance}', style: const TextStyle(fontWeight: FontWeight.bold)),
                              TextButton(
                                onPressed: () {
                                  _searchController.text = c.customerId;
                                  setState(() => _selectedIndex = 0);
                                  _runCustomerSearch();
                                },
                                child: const Text('Open Ledger →'),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildInventoryTab() {
    final inStockCount = _inventoryItems.where((e) => e.status == 'IN_STOCK').length;
    final allocatedCount = _inventoryItems.where((e) => e.status == 'ALLOCATED_TO_INSTALLMENT').length;
    final settledCount = _inventoryItems.where((e) => e.status == 'SETTLED_OWNED').length;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Wrap(
                spacing: 12,
                children: [
                  _kpiCard('Available (IN_STOCK)', '$inStockCount Units', Colors.green.shade700),
                  _kpiCard('On Installment', '$allocatedCount Units', Colors.orange.shade800),
                  _kpiCard('Customer Owned', '$settledCount Units', Colors.blueGrey),
                ],
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F4C81),
                  foregroundColor: Colors.white,
                ),
                onPressed: _showAddInventoryDialog,
                icon: const Icon(Icons.add_circle_outline),
                label: const Text('+ Add Appliance Stock'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_loadingInventory) const LinearProgressIndicator(),
          Expanded(
            child: _inventoryItems.isEmpty && !_loadingInventory
                ? const Center(child: Text('No serialized appliances in stock. Click "+ Add Appliance Stock" above.'))
                : Card(
                    child: SizedBox(
                      width: double.infinity,
                      child: SingleChildScrollView(
                        child: DataTable(
                          columns: const [
                            DataColumn(label: Text('Serial / IMEI #')),
                            DataColumn(label: Text('Appliance / Product Name')),
                            DataColumn(label: Text('Cash Price')),
                            DataColumn(label: Text('Lifecycle Status')),
                            DataColumn(label: Text('Action')),
                          ],
                          rows: _inventoryItems.map((item) {
                            Color badgeColor = Colors.green.shade700;
                            if (item.status == 'ALLOCATED_TO_INSTALLMENT') badgeColor = Colors.orange.shade800;
                            if (item.status == 'SETTLED_OWNED') badgeColor = Colors.blueGrey;

                            return DataRow(cells: [
                              DataCell(Text(item.serialNumber, style: const TextStyle(fontWeight: FontWeight.bold))),
                              DataCell(Text(item.productName)),
                              DataCell(Text('Rs. ${item.cashPrice}')),
                              DataCell(
                                Chip(
                                  label: Text(item.status, style: const TextStyle(color: Colors.white, fontSize: 11)),
                                  backgroundColor: badgeColor,
                                  visualDensity: VisualDensity.compact,
                                ),
                              ),
                              DataCell(
                                item.status == 'IN_STOCK'
                                    ? TextButton(
                                        onPressed: () {
                                          setState(() {
                                            _selectedSerialNumber = item.serialNumber;
                                            if (item.cashPrice != '0.00') {
                                              _priceCtrl.text = item.cashPrice;
                                            }
                                            _selectedIndex = 3;
                                          });
                                          _loadCustomersDirectory();
                                        },
                                        child: const Text('Sell on Installment →'),
                                      )
                                    : const Text('Locked', style: TextStyle(color: Colors.grey)),
                              ),
                            ]);
                          }).toList(),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomer360Tab() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onSubmitted: (_) => _runCustomerSearch(),
                  decoration: InputDecoration(
                    hintText: 'Enter Khata # (e.g. 48) for exact customer, or type Name (e.g. Attique)...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear screen',
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _expandedLedgerCustomer = null);
                              _runCustomerSearch();
                            },
                          )
                        : null,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                height: 52,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F4C81),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _searching ? null : _runCustomerSearch,
                  icon: const Icon(Icons.search),
                  label: const Text('Find Customer'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_searching) const LinearProgressIndicator(),
          if (_searchError != null)
            Text(_searchError!, style: const TextStyle(color: Colors.red)),
          Expanded(
            child: !_hasSearched
                ? _buildCommandCenterOverview()
                : _customers.isEmpty && !_searching
                    ? const Center(child: Text('No matching customer found.'))
                    : ListView.builder(
                        itemCount: _customers.length,
                        itemBuilder: (ctx, idx) {
                          final cust = _customers[idx];
                          final isLedgerOpen = _expandedLedgerCustomer?.id == cust.id;

                          return Card(
                            key: ValueKey('customer_card_${cust.id}'),
                            margin: const EdgeInsets.only(bottom: 14),
                            elevation: 2,
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${cust.fullName} (Khata #: ${cust.customerId})',
                                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                                            ),
                                            const SizedBox(height: 2),
                                            Text('Phone: ${cust.phonePrimary}  |  CNIC: ${cust.nationalId}'),
                                            Text('Address: ${cust.homeAddress}', style: const TextStyle(color: Colors.grey)),
                                            const SizedBox(height: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                              decoration: BoxDecoration(
                                                color: cust.guarantors.isEmpty ? Colors.orange.shade50 : Colors.teal.shade50,
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(
                                                  color: cust.guarantors.isEmpty ? Colors.orange.shade200 : Colors.teal.shade200,
                                                ),
                                              ),
                                              child: Row(
                                                children: [
                                                  Icon(
                                                    Icons.verified_user_outlined,
                                                    size: 18,
                                                    color: cust.guarantors.isEmpty ? Colors.orange.shade800 : Colors.teal.shade800,
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: cust.guarantors.isEmpty
                                                        ? Text(
                                                            'No Zamin (Guarantor) on file.',
                                                            style: TextStyle(color: Colors.orange.shade900, fontSize: 13),
                                                          )
                                                        : Column(
                                                            crossAxisAlignment: CrossAxisAlignment.start,
                                                            children: cust.guarantors
                                                                .map((g) => Text(
                                                                      'Zamin (${g.relationship}): ${g.fullName} • ${g.phone} • CNIC: ${g.nationalId}',
                                                                      style: TextStyle(
                                                                        color: Colors.teal.shade900,
                                                                        fontWeight: FontWeight.w600,
                                                                        fontSize: 13,
                                                                      ),
                                                                    ))
                                                                .toList(),
                                                          ),
                                                  ),
                                                  TextButton(
                                                    onPressed: () => _showAddGuarantorDialog(cust),
                                                    child: const Text('+ Add Zamin'),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                            decoration: BoxDecoration(
                                              color: Colors.blue.shade50,
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.end,
                                              children: [
                                                const Text('Active Balance', style: TextStyle(fontSize: 12)),
                                                Text(
                                                  'Rs. ${cust.totalActiveBalance}',
                                                  style: const TextStyle(
                                                    fontSize: 18,
                                                    fontWeight: FontWeight.bold,
                                                    color: Color(0xFF0F4C81),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: isLedgerOpen ? Colors.blueGrey : const Color(0xFF0F4C81),
                                              foregroundColor: Colors.white,
                                            ),
                                            onPressed: () {
                                              setState(() {
                                                _expandedLedgerCustomer = isLedgerOpen ? null : cust;
                                              });
                                            },
                                            icon: Icon(isLedgerOpen ? Icons.expand_less : Icons.receipt_long, size: 18),
                                            label: Text(isLedgerOpen ? 'Hide Ledger' : 'Open Ledger (${cust.contracts.length})'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  // Ledger contracts ONLY render when the cashier clicks "Open Ledger"
                                  if (isLedgerOpen) ...[
                                    const Divider(height: 24),
                                    if (cust.contracts.isEmpty)
                                      const Text('No installment contracts on file for this customer.')
                                    else
                                       ...(List<ContractModel>.from(cust.contracts)
                                             ..sort((a, b) {
                                               final aDone = a.status.toUpperCase() == 'COMPLETED' || a.status.toUpperCase() == 'SETTLED' ? 1 : 0;
                                               final bDone = b.status.toUpperCase() == 'COMPLETED' || b.status.toUpperCase() == 'SETTLED' ? 1 : 0;
                                               if (aDone != bDone) return aDone.compareTo(bDone);
                                               return b.id.compareTo(a.id);
                                             }))
                                           .map(
                                             (contract) => KeyedSubtree(
                                              key: ValueKey('contract_${contract.id}'),
                                              child: _buildContractSection(contract),
                                            ),
                                          ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildContractSection(ContractModel contract) {
    final isCompleted = contract.status == 'COMPLETED';
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Contract #${contract.contractNumber}  •  Status: ${contract.status}  •  Remaining: Rs. ${contract.remainingBalance}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              if (!isCompleted)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade700,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => _showCollectPaymentDialog(contract),
                      icon: const Icon(Icons.payments_outlined, size: 18),
                      label: const Text('Collect Cash'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => _showEarlySettlementDialog(contract),
                      icon: const Icon(Icons.done_all, size: 18),
                      label: const Text('Settle Early'),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 36,
              dataRowMinHeight: 36,
              dataRowMaxHeight: 42,
              columns: const [
                DataColumn(label: Text('#')),
                DataColumn(label: Text('Due Date')),
                DataColumn(label: Text('Expected')),
                DataColumn(label: Text('Paid')),
                DataColumn(label: Text('Remaining')),
                DataColumn(label: Text('Status')),
              ],
              rows: contract.schedules.map((s) {
                Color statusColor = Colors.orange;
                if (s.status == 'PAID') statusColor = Colors.green;
                if (s.status == 'OVERDUE') statusColor = Colors.red;

                return DataRow(cells: [
                  DataCell(Text('${s.installmentNumber}')),
                  DataCell(Text(s.dueDate)),
                  DataCell(Text('Rs. ${s.expectedAmount}')),
                  DataCell(Text('Rs. ${s.paidAmount}')),
                  DataCell(Text(
                    'Rs. ${s.remainingDue}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  )),
                  DataCell(
                    Chip(
                      label: Text(
                        s.status,
                        style: const TextStyle(color: Colors.white, fontSize: 11),
                      ),
                      backgroundColor: statusColor,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ]);
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNewContractTab() {
    final inStockItems = _inventoryItems.where((e) => e.status == 'IN_STOCK').toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Create New Installment Contract',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _allCustomers.any((c) => c.customerId == _selectedCustomerCode)
                              ? _selectedCustomerCode
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Select Customer',
                            border: OutlineInputBorder(),
                          ),
                          items: _allCustomers
                              .map((c) => DropdownMenuItem(
                                    value: c.customerId,
                                    child: Text('${c.fullName} (Code: ${c.customerId})'),
                                  ))
                              .toList(),
                          onChanged: (val) => setState(() => _selectedCustomerCode = val),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: 'Register New Customer',
                        onPressed: () async {
                          final createdCode = await _showAddCustomerDialog();
                          if (createdCode == null || !mounted) return;
                          await _loadCustomersDirectory();
                          if (!mounted) return;
                          setState(() {
                           _selectedCustomerCode = createdCode.toString();
                         });
                       },
                       icon: const Icon(Icons.person_add),
                     ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: inStockItems.any((i) => i.serialNumber == _selectedSerialNumber)
                              ? _selectedSerialNumber
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Select IN_STOCK Appliance Serial #',
                            border: OutlineInputBorder(),
                          ),
                          items: inStockItems
                              .map((item) => DropdownMenuItem(
                                    value: item.serialNumber,
                                    child: Text('${item.productName} — SN: ${item.serialNumber} (Rs. ${item.cashPrice})'),
                                  ))
                              .toList(),
                          onChanged: (val) {
                            setState(() {
                              _selectedSerialNumber = val;
                              final match = inStockItems.where((i) => i.serialNumber == val).firstOrNull;
                              if (match != null && match.cashPrice != '0.00') {
                                _priceCtrl.text = match.cashPrice;
                              }
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: 'Add New Appliance to Stock',
                        onPressed: _showAddInventoryDialog,
                        icon: const Icon(Icons.add_box),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _contractNoCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Contract / File Number (e.g. 208)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _priceCtrl,
                          decoration: const InputDecoration(labelText: 'Cash Price (Rs.)', border: OutlineInputBorder()),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _downPaymentCtrl,
                          decoration: const InputDecoration(labelText: 'Down Payment (Rs.)', border: OutlineInputBorder()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _tenureCtrl,
                          decoration: const InputDecoration(labelText: 'Tenure (Months)', border: OutlineInputBorder()),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _markupCtrl,
                          decoration: const InputDecoration(labelText: 'Markup %', border: OutlineInputBorder()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F4C81),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        if (_selectedCustomerCode == null || _selectedSerialNumber == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Please select both a Customer and an IN_STOCK Appliance.'),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        try {
                          final res = await ApiClient.instance.createContract(
                            customerId: _selectedCustomerCode!,
                            serializedItemId: _selectedSerialNumber!,
                            contractNumber: _contractNoCtrl.text.trim(),
                            tenureMonths: int.tryParse(_tenureCtrl.text.trim()) ?? 6,
                            productCashPrice: _priceCtrl.text.trim(),
                            downPayment: _downPaymentCtrl.text.trim(),
                            markupPercentage: _markupCtrl.text.trim(),
                          );
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Contract #${res['contract_number']} created! Remaining: Rs. ${res['remaining_balance']}'),
                              backgroundColor: Colors.green.shade800,
                            ),
                          );
                          _searchController.text = _selectedCustomerCode!;
                          setState(() => _selectedIndex = 0);
                          _runCustomerSearch();
                        } catch (e) {
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(ApiClient.extractErrorMessage(e)), backgroundColor: Colors.red),
                          );
                        }
                      },
                      child: const Text('Lock Serialized Unit & Generate Schedule'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOverdueRecoveryTab() {
    if (_loadingOverdue) {
      return const Center(child: CircularProgressIndicator());
    }
    final data = _overdueData;
    if (data == null) {
      return Center(
        child: ElevatedButton(
          onPressed: _loadOverdueDashboard,
          child: const Text('Load Overdue Recovery Dashboard'),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _kpiCard('Total Overdue Arrears', 'Rs. ${data.totalOverdueArrears}', Colors.red.shade700),
              _kpiCard('1–30 Days Bucket', 'Rs. ${data.agingBreakdown['1_to_30_days'] ?? "0.00"}', Colors.orange.shade800),
              _kpiCard('31–60 Days Bucket', 'Rs. ${data.agingBreakdown['31_to_60_days'] ?? "0.00"}', Colors.deepOrange),
              _kpiCard('90+ Days Critical', 'Rs. ${data.agingBreakdown['90_plus_days'] ?? "0.00"}', Colors.purple.shade900),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: data.delinquentSchedules.isEmpty
                ? const Center(
                    child: Text(
                      'Zero overdue installments! All active contracts are in good standing.',
                      style: TextStyle(fontSize: 16, color: Colors.green, fontWeight: FontWeight.w600),
                    ),
                  )
                : ListView.builder(
                    itemCount: data.delinquentSchedules.length,
                    itemBuilder: (ctx, i) {
                      final item = data.delinquentSchedules[i];
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Colors.red.shade100,
                            child: Text('${item.daysOverdue}d', style: TextStyle(color: Colors.red.shade900, fontSize: 12)),
                          ),
                          title: Text(
                            '${item.customerName} (Contract #${item.contractNumber} • Month ${item.installmentNumber})',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            'Phone: ${item.phonePrimary} | Address: ${item.homeAddress} | Serial: ${item.serialNumber}\nDue Date: ${item.dueDate} (${item.agingBucket})',
                          ),
                          isThreeLine: true,
                          trailing: Text(
                            'Rs. ${item.remainingDue}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.red.shade800,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _kpiCard(String title, String value, Color color) {
    return Container(
      width: 210,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }
}