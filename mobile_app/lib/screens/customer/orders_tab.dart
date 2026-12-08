import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/colors.dart';
import '../../core/config.dart';
import '../../services/customer_state.dart';
import 'orders/order_tracking_screen.dart';

class OrdersTab extends StatefulWidget {
  const OrdersTab({super.key});

  @override
  State<OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<OrdersTab> {
  final CustomerState _customerState = CustomerState();
  List<CustomerOrderModel> _backendOrders = [];

  @override
  void initState() {
    super.initState();
    _customerState.addListener(_onStateChange);
    _fetchBackendOrders();
  }

  Future<void> _fetchBackendOrders() async {
    try {
      final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 5)));
      final res = await dio.get(
        '${AppConfig.baseUrl}/orders',
        queryParameters: {'buyer_id': _customerState.customerId},
      );
      if (res.statusCode == 200 && res.data is Map && res.data['orders'] is List) {
        final raw = res.data['orders'] as List;
        final mapped = raw.map<CustomerOrderModel>((o) {
          final cropName = (o['crop_name'] ?? 'Fresh Produce').toString();
          final qty = (o['quantity'] as num?)?.toInt() ?? 1;
          final unitPrice = (o['unit_price'] as num?)?.toDouble() ?? 30.0;
          final total = (o['total_amount'] as num?)?.toDouble() ?? (unitPrice * qty);
          return CustomerOrderModel(
            orderId: (o['order_id'] ?? 'ORD-LIVE').toString(),
            items: [
              CartItemModel(
                id: (o['listing_id'] ?? cropName).toString(),
                name: cropName,
                priceNum: unitPrice,
                priceStr: '₹${unitPrice.toStringAsFixed(0)}/kg',
                imageUrl: '',
                farmer: (o['farmer_name'] ?? 'Direct Producer').toString(),
                qty: qty,
              ),
            ],
            totalAmount: total,
            date: (o['created_at'] ?? 'Recent').toString(),
            status: (o['status'] ?? 'CONFIRMED').toString().replaceAll('_', ' '),
            paymentMethod: (o['payment_method'] ?? 'RAZORPAY').toString(),
            address: (o['delivery_address'] ?? 'Bengaluru').toString(),
            deliveryOtp: o['delivery_otp']?.toString(),
          );
        }).toList();
        if (mounted) {
          setState(() => _backendOrders = mapped);
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _customerState.removeListener(_onStateChange);
    super.dispose();
  }

  void _onStateChange() {
    if (mounted) {
      setState(() {});
      _fetchBackendOrders();
    }
  }

  Future<void> _cancelOrder(CustomerOrderModel order) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Order?'),
        content: Text('Cancel Order #${order.orderId}? (Allowed within 24 hours of placement.)'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep Order')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel Order'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 6)));
      final res = await dio.post('${AppConfig.baseUrl}/orders/${order.orderId}/cancel');
      if (res.statusCode == 200) {
        for (final o in _backendOrders) {
          if (o.orderId == order.orderId) {
            o.status = 'CANCELLED';
          }
        }
        for (final o in _customerState.orders) {
          if (o.orderId == order.orderId) {
            o.status = 'CANCELLED';
          }
        }
        if (mounted) {
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Order #${order.orderId} cancelled.'), backgroundColor: Colors.red),
          );
        }
        await _fetchBackendOrders();
      }
    } on DioException catch (e) {
      final msg = (e.response?.data is Map) ? (e.response?.data['detail'] ?? 'Unable to cancel order') : 'Unable to cancel order';
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg.toString()), backgroundColor: Colors.red),
        );
      }
    } catch (_) {}
  }

  Color _getStatusColor(String status) {
    switch (status.toUpperCase()) {
      case 'DELIVERED':
        return const Color(0xFF2E7D32);
      case 'CANCELLED':
        return Colors.red.shade700;
      case 'PAID':
      case 'PROCESSING':
        return Colors.blue.shade700;
      case 'IN TRANSIT':
      case 'SHIPPED':
        return Colors.orange.shade800;
      default:
        return Colors.grey.shade700;
    }
  }

  @override
  Widget build(BuildContext context) {
    final localOrders = _customerState.orders;
    final seenIds = _backendOrders.map((o) => o.orderId).toSet();
    final orders = [
      ..._backendOrders,
      ...localOrders.where((o) => !seenIds.contains(o.orderId)),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFFDFBF7),
      appBar: AppBar(
        title: const Text("My Orders", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        centerTitle: true,
        backgroundColor: const Color(0xFF2E7D32),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _fetchBackendOrders,
            tooltip: 'Refresh Orders',
          ),
        ],
      ),
      body: orders.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(Icons.receipt_long_outlined, size: 70, color: Colors.grey),
                  SizedBox(height: 15),
                  Text("No orders placed yet", style: TextStyle(fontSize: 18, color: AppColors.text, fontWeight: FontWeight.bold)),
                  SizedBox(height: 6),
                  Text("Your order history will appear here", style: TextStyle(color: Colors.grey, fontSize: 13)),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: _fetchBackendOrders,
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
              itemCount: orders.length,
              separatorBuilder: (_, si) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final order = orders[index];
                final statusColor = _getStatusColor(order.status);

                return Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  color: const Color(0xFFF5F2EB),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => OrderTrackingScreen(order: order),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Header: Order ID & Status Badge
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.receipt, color: Color(0xFF2E7D32), size: 20),
                                  const SizedBox(width: 8),
                                  Text(
                                    order.orderId,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.text),
                                  ),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: statusColor),
                                ),
                                child: Text(
                                  order.status,
                                  style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 11),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // Purchased Produce Line Items
                          Column(
                            children: order.items.map((item) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  children: [
                                    Text("• ${item.name}", style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                                    const Spacer(),
                                    Text("${item.qty} ${item.unit}", style: const TextStyle(fontSize: 12, color: Colors.grey)),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),

                          const Divider(height: 20),

                          // Total & Address
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text("Total: ₹${order.totalAmount.toStringAsFixed(0)}", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF2E7D32))),
                                  Text("Paid via ${order.paymentMethod} • ${order.date}", style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                ],
                              ),
                              Row(
                                children: [
                                  if (order.status.toUpperCase() != 'DELIVERED' && order.status.toUpperCase() != 'CANCELLED')
                                    TextButton(
                                      onPressed: () => _cancelOrder(order),
                                      style: TextButton.styleFrom(
                                        foregroundColor: Colors.red.shade700,
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        minimumSize: Size.zero,
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      child: const Text("Cancel Order", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                    ),
                                  const SizedBox(width: 6),
                                  const Text("Track Order", style: TextStyle(color: Color(0xFF2E7D32), fontWeight: FontWeight.bold, fontSize: 12)),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.arrow_forward_ios, size: 12, color: Color(0xFF2E7D32)),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
              ),
            ),
    );
  }
}