import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/qistflow_models.dart';

class ApiClient {
  static final ApiClient instance = ApiClient._internal();
  late final Dio dio;
  UserSession? currentUser;

  static String get baseUrl {
    if (!kIsWeb && Platform.isAndroid) {
      return 'http://10.0.2.2:8000/api/v1';
    }
    return 'http://127.0.0.1:8000/api/v1';
  }

  ApiClient._internal() {
    dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        headers: {'Content-Type': 'application/json'},
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final prefs = await SharedPreferences.getInstance();
          final token = prefs.getString('access_token');
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
        onError: (DioException error, handler) async {
          if (error.response?.statusCode == 401 &&
              !error.requestOptions.path.contains('/auth/login/')) {
            final refreshed = await _tryRefreshToken();
            if (refreshed) {
              final prefs = await SharedPreferences.getInstance();
              final newToken = prefs.getString('access_token');
              error.requestOptions.headers['Authorization'] = 'Bearer $newToken';
              final cloneReq = await dio.fetch(error.requestOptions);
              return handler.resolve(cloneReq);
            }
          }
          return handler.next(error);
        },
      ),
    );
  }

  Future<bool> _tryRefreshToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final refresh = prefs.getString('refresh_token');
      if (refresh == null) return false;

      final refreshDio = Dio(BaseOptions(baseUrl: baseUrl));
      final res = await refreshDio.post('/auth/refresh/', data: {'refresh': refresh});

      if (res.statusCode == 200) {
        await prefs.setString('access_token', res.data['access']);
        if (res.data['refresh'] != null) {
          await prefs.setString('refresh_token', res.data['refresh']);
        }
        return true;
      }
    } catch (_) {}
    return false;
  }

  static String extractErrorMessage(dynamic error) {
    if (error is DioException && error.response?.data != null) {
      final data = error.response!.data;
      if (data is Map) {
        if (data['error'] != null) return data['error'].toString();
        if (data['detail'] != null) return data['detail'].toString();
        return data.entries.map((e) => '${e.key}: ${e.value}').join('\n');
      }
      final raw = data.toString();
      if (raw.contains('<title>')) {
        final start = raw.indexOf('<title>') + 7;
        final end = raw.indexOf('</title>');
        if (end > start) {
          return 'Server Error: ${raw.substring(start, end).replaceAll(RegExp(r'\s+'), ' ').trim()}';
        }
      }
      return raw.length > 250 ? '${raw.substring(0, 250)}...' : raw;
    }
    return error.toString();
  }

  // 1. Auth Login
  Future<UserSession> login(String username, String password) async {
    final res = await dio.post('/auth/login/', data: {
      'username': username.trim(),
      'password': password,
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('access_token', res.data['access']);
    await prefs.setString('refresh_token', res.data['refresh']);

    currentUser = UserSession.fromJson(res.data['user'] ?? {});
    return currentUser!;
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    await prefs.remove('refresh_token');
    currentUser = null;
  }

  // 2. Customer 360 Search
  Future<List<Customer360Model>> searchCustomers(String query) async {
    final res = await dio.get('/customers/search/', queryParameters: {'q': query});
    final list = res.data as List<dynamic>;
    return list.map((e) => Customer360Model.fromJson(e as Map<String, dynamic>)).toList();
  }

  // 3. Collect FIFO Counter Cash
  Future<Map<String, dynamic>> collectPayment({
    required String contractId,
    required String amount,
    required String manualReceiptNo,
    String notes = '',
  }) async {
    final res = await dio.post('/payments/collect/', data: {
      'contract_id': contractId,
      'amount': amount,
      'manual_receipt_no': manualReceiptNo,
      'collector_notes': notes,
    });
    return Map<String, dynamic>.from(res.data);
  }

  // 4. Early Contract Settlement
  Future<Map<String, dynamic>> settleContractEarly({
    required String contractId,
    required String cashCollected,
    required String discountAmount,
    required String manualReceiptNo,
    String notes = '',
  }) async {
    final res = await dio.post('/contracts/settle-early/', data: {
      'contract_id': contractId,
      'cash_collected': cashCollected,
      'discount_amount': discountAmount,
      'manual_receipt_no': manualReceiptNo,
      'collector_notes': notes,
    });
    return Map<String, dynamic>.from(res.data);
  }

  // 5. Create New Installment Contract
  Future<Map<String, dynamic>> createContract({
    required String customerId,
    required String serializedItemId,
    required String contractNumber,
    required int tenureMonths,
    required String productCashPrice,
    required String downPayment,
    required String markupPercentage,
  }) async {
    final res = await dio.post('/contracts/create/', data: {
      'shop_id': currentUser?.shopId ?? 1,
      'customer_id': customerId,
      'serialized_item_id': serializedItemId,
      'contract_number': contractNumber,
      'tenure_months': tenureMonths,
      'product_cash_price': productCashPrice,
      'down_payment': downPayment,
      'markup_percentage': markupPercentage,
    });
    return Map<String, dynamic>.from(res.data);
  }

  // 6. Overdue Recovery Dashboard
  Future<OverdueDashboardResponse> fetchOverdueDashboard() async {
    final res = await dio.get('/contracts/overdue/');
    return OverdueDashboardResponse.fromJson(res.data as Map<String, dynamic>);
  }

  // 7. List All Customers
  Future<List<Customer360Model>> fetchAllCustomers() async {
    final res = await dio.get('/customers/');
    final list = res.data as List<dynamic>;
    return list.map((e) => Customer360Model.fromJson(e as Map<String, dynamic>)).toList();
  }

  // 8. Register New Customer (with Guarantor model fields)
  Future<Customer360Model> createCustomer({
    required String customerId,
    required String fullName,
    required String phonePrimary,
    required String nationalId,
    required String homeAddress,
    String guarantorName = '',
    String guarantorRelationship = '',
    String guarantorPhone = '',
    String guarantorCnic = '',
    String guarantorAddress = '',
  }) async {
    final res = await dio.post('/customers/', data: {
      'customer_id': customerId,
      'full_name': fullName,
      'phone_primary': phonePrimary,
      'national_id': nationalId,
      'home_address': homeAddress,
      'guarantor_name': guarantorName,
      'guarantor_relationship': guarantorRelationship,
      'guarantor_phone': guarantorPhone,
      'guarantor_cnic': guarantorCnic,
      'guarantor_address': guarantorAddress,
    });
    return Customer360Model.fromJson(res.data as Map<String, dynamic>);
  }

  // 9. List Inventory Items
  Future<List<InventoryItemModel>> fetchInventory({String? status}) async {
    final res = await dio.get(
      '/inventory/',
      queryParameters: status != null ? {'status': status} : null,
    );
    final list = res.data as List<dynamic>;
    return list.map((e) => InventoryItemModel.fromJson(e as Map<String, dynamic>)).toList();
  }

  // 10. Add New Serialized Appliance to Inventory
  Future<InventoryItemModel> addInventoryItem({
    required String productName,
    required String serialNumber,
    required String cashPrice,
  }) async {
    final res = await dio.post('/inventory/', data: {
      'product_name': productName,
      'serial_number': serialNumber,
      'cash_price': cashPrice,
    });
    return InventoryItemModel.fromJson(res.data as Map<String, dynamic>);
  }

  // 11. Add Guarantor to an Existing Customer
  Future<void> addGuarantor({
    required String customerId,
    required String fullName,
    required String relationship,
    required String phone,
    required String nationalId,
    required String homeAddress,
  }) async {
    await dio.post('/customers/add-guarantor/', data: {
      'customer_id': customerId,
      'full_name': fullName,
      'relationship': relationship,
      'phone': phone,
      'national_id': nationalId,
      'home_address': homeAddress,
    });
  }
}