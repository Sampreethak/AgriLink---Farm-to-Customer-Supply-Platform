import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../core/colors.dart';
import '../../../core/config.dart';
import '../../../services/customer_state.dart';

class OrderTrackingScreen extends StatefulWidget {
  final CustomerOrderModel? order;
  const OrderTrackingScreen({super.key, this.order});

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen> {
  late String _status;
  String? _driverName;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _status = (widget.order?.status ?? 'CONFIRMED').toUpperCase();
    _fetchLiveOrderStatus();
  }

  int get _currentStep {
    final s = _status.toUpperCase().replaceAll('_', ' ');
    if (s == 'DELIVERED') return 3;
    if (s == 'IN TRANSIT' || s == 'SHIPPED') return 2;
    if (s == 'ACCEPTED' || s == 'COLLECTED' || s == 'PACKED') return 1;
    return 0;
  }

  Future<void> _fetchLiveOrderStatus() async {
    final orderId = widget.order?.orderId;
    if (orderId == null || orderId.isEmpty) return;

    setState(() => _isRefreshing = true);
    try {
      final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 5)));
      final res = await dio.get('${AppConfig.baseUrl}/orders/$orderId');
      if (res.statusCode == 200 && res.data is Map) {
        final data = res.data as Map;
        if (mounted) {
          setState(() {
            if (data['status'] != null) {
              _status = data['status'].toString().toUpperCase().replaceAll('_', ' ');
            }
            if (data['driver_name'] != null && data['driver_name'].toString().isNotEmpty) {
              _driverName = data['driver_name'].toString();
            }
          });
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final step = _currentStep;
    final itemSummary = order != null && order.items.isNotEmpty
        ? order.items.map((i) => '${i.name} (${i.qty})').join(', ')
        : 'Fresh Farm Produce';

    final List<Map<String, dynamic>> trackingSteps = [
      {
        "title": "Order Confirmed",
        "desc": "Order placed & farmer notified",
        "icon": Icons.assignment_turned_in,
      },
      {
        "title": "Quality Verified & Packed",
        "desc": "Graded and packed at origin farm / corridor hub",
        "icon": Icons.verified,
      },
      {
        "title": "Out For Delivery",
        "desc": _driverName != null
            ? "Delivery Partner '$_driverName' is in transit"
            : "Assigned to Delivery Partner for highway & last-mile drop",
        "icon": Icons.local_shipping,
      },
      {
        "title": "Delivered",
        "desc": "Delivered to ${order?.address ?? 'customer address'}",
        "icon": Icons.home,
      },
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text("Live Order Tracking"),
        backgroundColor: AppColors.primaryGreen,
        actions: [
          IconButton(
            icon: _isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            onPressed: _isRefreshing ? null : _fetchLiveOrderStatus,
            tooltip: 'Refresh Live Status',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Order #${order?.orderId ?? 'LIVE'}",
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "$itemSummary • ${order?.date ?? 'Recent'}",
                        style: const TextStyle(color: Colors.grey, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: step == 3 ? Colors.green.shade100 : Colors.blue.shade100,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Text(
                    _status,
                    style: TextStyle(
                      color: step == 3 ? Colors.green.shade700 : Colors.blue.shade700,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            if (order != null)
              Card(
                color: const Color(0xFFF5F2EB),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Total Paid: ₹${order.totalAmount.toStringAsFixed(2)} (${order.paymentMethod})",
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "Delivery Address: ${order.address}",
                        style: const TextStyle(fontSize: 13, color: Colors.black87),
                      ),
                      if (order.deliveryOtp != null && order.deliveryOtp!.isNotEmpty && step < 3) ...[
                        const SizedBox(height: 6),
                        Text(
                          "Delivery OTP (share with Delivery Partner): ${order.deliveryOtp}",
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.deepOrange.shade700),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 20),

            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: trackingSteps.length,
              itemBuilder: (context, index) {
                final stepItem = trackingSteps[index];
                final isDone = index <= step;
                final isCurrent = index == step;

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: isDone ? AppColors.primaryGreen : Colors.grey.shade300,
                          child: Icon(
                            stepItem['icon'],
                            color: isDone ? Colors.white : Colors.grey.shade600,
                            size: 20,
                          ),
                        ),
                        if (index < trackingSteps.length - 1)
                          Container(
                            width: 3,
                            height: 45,
                            color: index < step ? AppColors.primaryGreen : Colors.grey.shade300,
                          ),
                      ],
                    ),
                    const SizedBox(width: 15),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              stepItem['title'],
                              style: TextStyle(
                                fontWeight: isCurrent ? FontWeight.bold : FontWeight.w600,
                                fontSize: 16,
                                color: isDone ? AppColors.text : Colors.grey,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              stepItem['desc'],
                              style: const TextStyle(fontSize: 13, color: Colors.grey),
                            ),
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),

            if (_driverName != null) ...[
              const SizedBox(height: 10),
              Card(
                elevation: 2,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        radius: 24,
                        backgroundColor: AppColors.primaryGreen,
                        child: Icon(Icons.person, color: Colors.white),
                      ),
                      const SizedBox(width: 15),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "$_driverName (Delivery Partner)",
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            const SizedBox(height: 4),
                            const Text("Assigned via AgriLink Dispatch"),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
