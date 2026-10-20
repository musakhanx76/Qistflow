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
    // Do not auto-search on startup so the counter screen starts clean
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

  Future<void> _showAddCustomerDialog() async {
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

    await showDialog(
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
                        Navigator.pop(ctx);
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
    final cashCtrl = TextEditingController();
    final discountCtrl = TextEditingController(text: '0.00');
    final slipCtrl = TextEditingController();
    String? modalError;
    bool submitting = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Early Settlement — Contract #${contract.contractNumber}'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total Remaining to Settle: Rs. ${contract.remainingBalance}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const Text(
                  'Note: Cash Collected + Markup Discount must equal Remaining Balance.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                if (modalError != null)
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 12),
                    color: Colors.red.shade50,
                    child: Text(modalError!, style: TextStyle(color: Colors.red.shade800, fontSize: 13)),
                  ),
                TextField(
                  controller: cashCtrl,
                  decoration: const InputDecoration(labelText: 'Net Cash Collected (Rs.)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: discountCtrl,
                  decoration: const InputDecoration(labelText: 'Markup Discount Write-Off (Rs.)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: slipCtrl,
                  decoration: const InputDecoration(labelText: 'Paper Receipt Slip #', border: OutlineInputBorder()),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: submitting
                  ? null
                  : () async {
                      setModalState(() {
                        submitting = true;
                        modalError = null;
                      });
                      try {
                        final res = await ApiClient.instance.settleContractEarly(
                          contractId: contract.contractNumber,
                          cashCollected: cashCtrl.text.trim(),
                          discountAmount: discountCtrl.text.trim(),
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
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ApiClient.instance.currentUser;

    Widget activeBody;
    switch (_selectedIndex) {
      case 0:
        activeBody = _buildCustomer360Tab();
        break;
      case 1:
        activeBody = _buildCustomersDirectoryTab();
        break;
      case 2:
        activeBody = _buildInventoryTab();
        break;
      case 3:
        activeBody = _buildNewContractTab();
        break;
      default:
        activeBody = _buildOverdueRecoveryTab();
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F4C81),
        foregroundColor: Colors.white,
        title: Text('QistFlow — ${user?.shopName ?? "Counter POS"}'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text('Cashier: ${user?.username ?? "Admin"}', style: const TextStyle(fontSize: 14)),
            ),
          ),
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await ApiClient.instance.logout();
              if (!mounted) return;
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const LoginScreen()),
              );
            },
          ),
        ],
      ),
      body: activeBody,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) {
          setState(() => _selectedIndex = idx);
          if (idx == 1) _loadCustomersDirectory();
          if (idx == 2) _loadInventory();
          if (idx == 3) {
            _loadCustomersDirectory();
            _loadInventory();
          }
          if (idx == 4) _loadOverdueDashboard();
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.point_of_sale_outlined),
            selectedIcon: Icon(Icons.point_of_sale),
            label: 'Counter & 360',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_alt_outlined),
            selectedIcon: Icon(Icons.people_alt),
            label: 'Customers',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_outlined),
            selectedIcon: Icon(Icons.inventory),
            label: 'Inventory Stock',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_box_outlined),
            selectedIcon: Icon(Icons.add_box),
            label: 'New Contract',
          ),
          NavigationDestination(
            icon: Icon(Icons.warning_amber_rounded),
            selectedIcon: Icon(Icons.warning_rounded),
            label: 'Overdue Recovery',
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
                    hintText: 'Search by Customer ID (e.g. 46), Name (Tariq), Phone, or CNIC...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear screen',
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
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
                  label: const Text('Search Ledger'),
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
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.person_search_outlined, size: 64, color: Colors.blueGrey.shade200),
                        const SizedBox(height: 12),
                        const Text(
                          'Ready at Counter',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.blueGrey),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Enter a Customer Code, Name, Phone, or CNIC above to open their installment ledger.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  )
                : _customers.isEmpty && !_searching
                    ? const Center(child: Text('No matching customers found.'))
                    : ListView.builder(
                        itemCount: _customers.length,
                        itemBuilder: (ctx, idx) {
                          final cust = _customers[idx];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 16),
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
                                              '${cust.fullName} (Code: ${cust.customerId})',
                                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                                            ),
                                            Text('Phone: ${cust.phonePrimary}  |  CNIC: ${cust.nationalId}'),
                                            Text('Address: ${cust.homeAddress}', style: const TextStyle(color: Colors.grey)),
                                            const SizedBox(height: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                              decoration: BoxDecoration(
                                                color: cust.guarantors.isEmpty
                                                    ? Colors.orange.shade50
                                                    : Colors.teal.shade50,
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(
                                                  color: cust.guarantors.isEmpty
                                                      ? Colors.orange.shade200
                                                      : Colors.teal.shade200,
                                                ),
                                              ),
                                              child: Row(
                                                children: [
                                                  Icon(
                                                    Icons.verified_user_outlined,
                                                    size: 20,
                                                    color: cust.guarantors.isEmpty
                                                        ? Colors.orange.shade800
                                                        : Colors.teal.shade800,
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: cust.guarantors.isEmpty
                                                        ? Text(
                                                            'No Guarantor (Zamin) recorded for this customer.',
                                                            style: TextStyle(
                                                              color: Colors.orange.shade900,
                                                              fontSize: 13,
                                                              fontWeight: FontWeight.w500,
                                                            ),
                                                          )
                                                        : Column(
                                                            crossAxisAlignment: CrossAxisAlignment.start,
                                                            children: cust.guarantors
                                                                .map(
                                                                  (g) => Text(
                                                                    'Zamin (${g.relationship}): ${g.fullName}  •  Phone: ${g.phone}  •  CNIC: ${g.nationalId}  •  Address: ${g.homeAddress}',
                                                                    style: TextStyle(
                                                                      color: Colors.teal.shade900,
                                                                      fontWeight: FontWeight.w600,
                                                                      fontSize: 13,
                                                                    ),
                                                                  ),
                                                                )
                                                                .toList(),
                                                          ),
                                                  ),
                                                  TextButton.icon(
                                                    onPressed: () => _showAddGuarantorDialog(cust),
                                                    icon: const Icon(Icons.person_add_alt_1, size: 16),
                                                    label: const Text('+ Add Zamin'),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: Colors.blue.shade50,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          children: [
                                            const Text('Total Active Balance', style: TextStyle(fontSize: 12)),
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
                                    ],
                                  ),
                                  const Divider(height: 24),
                                  ...cust.contracts.map((contract) => _buildContractSection(contract)),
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
                        onPressed: _showAddCustomerDialog,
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