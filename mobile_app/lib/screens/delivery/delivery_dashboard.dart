import '../auth/login_screen.dart';
import '../../services/auth_service.dart';
import '../../widgets/role_switcher_tile.dart';
import '../../services/report_download_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/colors.dart';
import '../../core/config.dart';
import '../../services/platform_state.dart';
import '../customer/fair_pricing_screen.dart';
import '../auth/role_selection_screen.dart';
import '../common/persona_chat_screen.dart';
import '../../services/translation_service.dart';

class DeliveryDashboard extends StatefulWidget {
  const DeliveryDashboard({super.key});

  @override
  State<DeliveryDashboard> createState() => _DeliveryDashboardState();
}

class _DeliveryDashboardState extends State<DeliveryDashboard> {
  final PlatformState _platformState = PlatformState();
  int _currentIndex = 0;
  bool isOnline = true;

  @override
  Widget build(BuildContext context) {
    final user = _platformState.currentUser;

    final List<Widget> tabs = [
      JobBoardTab(isOnline: isOnline),
      const ActiveDeliveryTab(),
      const DeliveryEarningsTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(user.fullName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            Text(
              "${user.region} • 14% Value Share Partner",
              style: const TextStyle(fontSize: 10, color: Colors.white70),
            ),
          ],
        ),
        backgroundColor: AppColors.primaryGreen,
        foregroundColor: Colors.white,
        actions: [
          const PersonaLanguageSelector(persona: 'DELIVERY'),
          IconButton(
            icon: const Icon(Icons.forum_outlined),
            tooltip: 'Multilingual Chat (Farmer / Customer / Aggregator)',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PersonaChatScreen(
                    currentPersona: 'DELIVERY',
                    currentUserName: user.fullName,
                  ),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.download),
            tooltip: 'Download My Tri-Service Report',
            onPressed: () => ReportDownloadService.downloadUserReport(
              context,
              userIdentifier: user.id,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.analytics_outlined),
            tooltip: 'Dynamic Pricing Oracle',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const FairPricingScreen()),
              );
            },
          ),
          Row(
            children: [
              Text(
                isOnline ? "ON" : "OFF",
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isOnline ? Colors.white : Colors.white70),
              ),
              Switch(
                value: isOnline,
                activeThumbColor: Colors.white,
                activeTrackColor: Colors.green.shade900,
                inactiveThumbColor: Colors.grey,
                inactiveTrackColor: Colors.black26,
                onChanged: (val) {
                  setState(() {
                    isOnline = val;
                  });
                },
              ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings & Change Role',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const DashboardSettingsScreen(dashboardName: 'Delivery'),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await AuthService().logout();
              if (context.mounted) {
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                  (route) => false,
                );
              }
            },
          )
        ],
      ),
      body: tabs[_currentIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        height: 70,
        indicatorColor: Colors.green.shade100,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore), label: "Job Board"),
          NavigationDestination(icon: Icon(Icons.navigation_outlined), selectedIcon: Icon(Icons.navigation), label: "Active Trip"),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: "Earnings"),
        ],
        onDestinationSelected: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
      ),
    );
  }
}

// ----------------------------------------------------
// Tab 1: Job Board (Live Synced with Customer Orders)
// ----------------------------------------------------
class JobBoardTab extends StatefulWidget {
  final bool isOnline;
  const JobBoardTab({super.key, required this.isOnline});

  @override
  State<JobBoardTab> createState() => _JobBoardTabState();
}

class _JobBoardTabState extends State<JobBoardTab> {
  final PlatformState _platformState = PlatformState();
  List<PlatformOrder> _backendJobs = [];
  bool _isLoadingJobs = false;

  @override
  void initState() {
    super.initState();
    _platformState.addListener(_onPlatformChange);
    _fetchBackendOrders();
  }

  @override
  void dispose() {
    _platformState.removeListener(_onPlatformChange);
    super.dispose();
  }

  void _onPlatformChange() {
    if (mounted) setState(() {});
  }

  Future<void> _updateOrderStatusEverywhere(String orderId, String newStatus, {String? driverName}) async {
    for (final j in _backendJobs) {
      if (j.orderId == orderId) {
        j.status = newStatus;
      }
    }
    _platformState.updateOrderStatus(orderId, newStatus, driverName: driverName);
    if (mounted) setState(() {});
    try {
      final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 5)));
      await dio.patch(
        '${AppConfig.baseUrl}/orders/$orderId/status',
        data: {
          'status': newStatus,
          if (driverName != null && driverName.isNotEmpty) 'driver_name': driverName,
        },
      );
    } catch (_) {}
  }

  Future<void> _fetchBackendOrders() async {
    setState(() => _isLoadingJobs = true);
    try {
      final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 5)));
      final res = await dio.get('${AppConfig.baseUrl}/orders');
      if (res.statusCode == 200 && res.data is Map && res.data['orders'] is List) {
        final rawList = res.data['orders'] as List;
        final mapped = rawList.map<PlatformOrder>((o) {
          final total = (o['total_amount'] as num?)?.toDouble() ?? 0.0;
          final qty = (o['quantity'] as num?)?.toDouble() ?? 1.0;
          final unitPrice = (o['unit_price'] as num?)?.toDouble() ?? 30.0;
          final cropName = o['crop_name']?.toString() ?? 'Fresh Produce';
          final farmerName = o['farmer_name']?.toString() ?? 'Cluster Farm';
          return PlatformOrder(
            orderId: o['order_id']?.toString() ?? 'ORD-LIVE',
            customerId: o['buyer_id']?.toString() ?? '',
            customerName: o['customer_name']?.toString() ?? 'Customer',
            customerEmail: '',
            deliveryAddress: o['delivery_address']?.toString() ?? 'Bengaluru',
            paymentMethod: o['payment_method']?.toString() ?? 'RAZORPAY',
            items: [
              PlatformOrderItem(
                id: o['listing_id']?.toString() ?? cropName,
                cropName: cropName,
                title: cropName,
                quantity: qty,
                pricePerKg: unitPrice,
                farmerName: farmerName,
                imageUrl: '',
              ),
            ],
            totalAmount: total,
            farmerPayout: total * 0.68,
            aggregatorShare: total * 0.10,
            deliveryPayout: (o['delivery_payout'] as num?)?.toDouble() ?? (total * 0.14),
            platformFee: total * 0.08,
            status: (o['status']?.toString() == 'PAID' || o['status']?.toString() == 'CONFIRMED')
                ? 'CONFIRMED'
                : (o['status']?.toString() ?? 'CONFIRMED'),
            createdAt: DateTime.now(),
          );
        }).toList();
        if (mounted) {
          setState(() => _backendJobs = mapped);
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoadingJobs = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isOnline) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.wifi_off, size: 70, color: Colors.grey),
            SizedBox(height: 15),
            Text("You are Offline", style: TextStyle(fontSize: 18, color: Colors.grey)),
            Text("Switch to ONLINE from top header to receive dispatch requests.", style: TextStyle(color: Colors.grey)),
          ],
        ),
      );
    }

    final localJobs = _platformState.getDeliveryJobBoard();
    final seenIds = localJobs.map((j) => j.orderId).toSet();
    final liveJobs = [
      ..._backendJobs.where((j) => !seenIds.contains(j.orderId) && j.status != 'DELIVERED' && j.status != 'CANCELLED'),
      ...localJobs.where((j) => j.status != 'CANCELLED'),
    ];
    final localPast = _platformState.allOrders.where((o) => o.status == 'DELIVERED' || o.status == 'CANCELLED').toList();
    final seenPastIds = localPast.map((o) => o.orderId).toSet();
    final deliveredJobs = [
      ...localPast,
      ..._backendJobs.where((j) => (j.status == 'DELIVERED' || j.status == 'CANCELLED') && !seenPastIds.contains(j.orderId)),
    ];

    if (liveJobs.isEmpty && deliveredJobs.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.check_circle_outline, size: 64, color: Colors.green),
            const SizedBox(height: 12),
            const Text("All delivery trips completed!", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const Text("New orders from customers will appear here automatically.", style: TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _isLoadingJobs ? null : _fetchBackendOrders,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text("Refresh Orders"),
            ),
          ],
        ),
      );
    }

    final combinedItems = [...liveJobs, ...deliveredJobs];

    return RefreshIndicator(
      onRefresh: _fetchBackendOrders,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: combinedItems.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "Deliveries (${liveJobs.length} Active • ${deliveredJobs.length} Past)",
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  TextButton.icon(
                    onPressed: _isLoadingJobs ? null : _fetchBackendOrders,
                    icon: const Icon(Icons.refresh, size: 16),
                    label: Text(_isLoadingJobs ? "Syncing..." : "Refresh"),
                  ),
                ],
              ),
            );
          }
          final job = combinedItems[index - 1];
          final bool isDelivered = job.status == 'DELIVERED' || job.status == 'CANCELLED';
          final bool isCancelled = job.status == 'CANCELLED';
          final payout = job.deliveryPayout > 0 ? "₹${job.deliveryPayout.toStringAsFixed(0)}" : "₹250";
          final itemsSummary = "${job.items.length} Produce Item(s) (${job.items.map((i) => i.cropName).join(', ')})";
          final isAssigned = job.status == 'IN_TRANSIT';

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (index - 1 == liveJobs.length && deliveredJobs.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(top: liveJobs.isNotEmpty ? 12 : 0, bottom: 10),
                  child: Text(
                    "Previous Delivered Orders (${deliveredJobs.length})",
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF1B5E20)),
                  ),
                ),
              Card(
                margin: const EdgeInsets.only(bottom: 15),
                color: isDelivered ? const Color(0xFFF5F8F5) : null,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text("Order #${job.orderId}", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: isCancelled
                                  ? Colors.red.shade50
                                  : (isDelivered ? Colors.green.shade100 : Colors.green.shade50),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: isCancelled ? Colors.red.shade200 : Colors.green.shade200),
                            ),
                            child: Text(
                              isCancelled
                                  ? "CANCELLED"
                                  : (isDelivered ? "DELIVERED • $payout" : "14% Logistics Share: $payout"),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isCancelled ? Colors.red.shade700 : Colors.green,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                const Divider(height: 20),
                _locationRow(Icons.radio_button_checked, "Pickup: Mandya Agro Hub / ${job.items.firstOrNull?.farmerName ?? 'Cluster Farm'}", Colors.orange),
                const SizedBox(height: 8),
                _locationRow(Icons.location_on, "Dropoff: ${job.customerName} (${job.deliveryAddress})", Colors.green),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.shopping_basket, size: 16, color: Colors.grey),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(itemsSummary, style: const TextStyle(color: Colors.grey, fontSize: 12), overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
                if (!isDelivered) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      if (!isAssigned)
                        Expanded(
                          child: ElevatedButton.icon(
                            icon: const Icon(Icons.check, size: 16),
                            label: const Text("Accept & Start Pickup"),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryGreen,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () async {
                              final driverName = _platformState.currentUser.fullName;
                              await _updateOrderStatusEverywhere(
                                job.orderId,
                                'IN_TRANSIT',
                                driverName: driverName,
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    backgroundColor: AppColors.primaryGreen,
                                    content: Text("Order #${job.orderId} accepted! Now IN TRANSIT."),
                                  ),
                                );
                              }
                            },
                          ),
                        )
                      else ...[
                        Expanded(
                          child: ElevatedButton.icon(
                            icon: const Icon(Icons.done_all, size: 16),
                            label: const Text("Complete & Mark Delivered"),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue.shade700,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () async {
                              await _updateOrderStatusEverywhere(job.orderId, 'DELIVERED');
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    backgroundColor: Colors.green,
                                    content: Text("Order #${job.orderId} DELIVERED ($payout credited)."),
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
            ],
          );
      },
      ),
    );
  }

  Widget _locationRow(IconData icon, String text, Color color) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }
}

// ----------------------------------------------------
// Tab 2: Active Delivery Trip
// ----------------------------------------------------
class ActiveDeliveryTab extends StatefulWidget {
  const ActiveDeliveryTab({super.key});

  @override
  State<ActiveDeliveryTab> createState() => _ActiveDeliveryTabState();
}

class _ActiveDeliveryTabState extends State<ActiveDeliveryTab> {
  List<PlatformOrder> _backendInTransit = [];

  @override
  void initState() {
    super.initState();
    _fetchInTransit();
  }

  Future<void> _fetchInTransit() async {
    try {
      final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 5)));
      final res = await dio.get('${AppConfig.baseUrl}/orders');
      if (res.statusCode == 200 && res.data is Map && res.data['orders'] is List) {
        final raw = res.data['orders'] as List;
        final mapped = raw
            .where((o) => o is Map && o['status']?.toString().toUpperCase() == 'IN_TRANSIT')
            .map<PlatformOrder>((o) {
          final total = (o['total_amount'] as num?)?.toDouble() ?? 0.0;
          final cropName = o['crop_name']?.toString() ?? 'Fresh Produce';
          return PlatformOrder(
            orderId: o['order_id']?.toString() ?? 'ORD-LIVE',
            customerId: o['buyer_id']?.toString() ?? '',
            customerName: o['customer_name']?.toString() ?? 'Customer',
            customerEmail: '',
            deliveryAddress: o['delivery_address']?.toString() ?? 'Bengaluru',
            paymentMethod: o['payment_method']?.toString() ?? 'RAZORPAY',
            items: [
              PlatformOrderItem(
                id: o['listing_id']?.toString() ?? cropName,
                cropName: cropName,
                title: cropName,
                quantity: (o['quantity'] as num?)?.toDouble() ?? 1.0,
                pricePerKg: (o['unit_price'] as num?)?.toDouble() ?? 30.0,
                farmerName: o['farmer_name']?.toString() ?? 'Cluster Farm',
                imageUrl: '',
              ),
            ],
            totalAmount: total,
            farmerPayout: total * 0.68,
            aggregatorShare: total * 0.10,
            deliveryPayout: (o['delivery_payout'] as num?)?.toDouble() ?? (total * 0.14),
            platformFee: total * 0.08,
            status: 'IN_TRANSIT',
            createdAt: DateTime.now(),
          );
        }).toList();
        if (mounted) setState(() => _backendInTransit = mapped);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final state = PlatformState();
    final localInTransit = state.allOrders.where((o) => o.status == 'IN_TRANSIT').toList();
    final seenIds = localInTransit.map((o) => o.orderId).toSet();
    final inTransit = [
      ...localInTransit,
      ..._backendInTransit.where((o) => !seenIds.contains(o.orderId)),
    ];

    return RefreshIndicator(
      onRefresh: _fetchInTransit,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text("Active Delivery Route", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                IconButton(onPressed: _fetchInTransit, icon: const Icon(Icons.refresh)),
              ],
            ),
            const SizedBox(height: 5),
            const Text("Mandya ➔ Bengaluru Highway Cold Chain Highway Route (85 km).", style: TextStyle(color: Colors.grey, fontSize: 13)),
            const SizedBox(height: 15),

            // Map Simulation Box
            Container(
              height: 180,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: Colors.green.shade50,
                border: Border.all(color: Colors.green.shade200),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Icon(Icons.local_shipping, size: 60, color: AppColors.primaryGreen),
                  Positioned(
                    bottom: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                      child: Text(
                        inTransit.isNotEmpty ? "En Route: Order #${inTransit.first.orderId}" : "No Active Trip In Transit",
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            if (inTransit.isNotEmpty) ...[
              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("Trip Order #${inTransit.first.orderId}", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      const SizedBox(height: 6),
                      Text("Customer: ${inTransit.first.customerName}"),
                      Text("Destination: ${inTransit.first.deliveryAddress}"),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryGreen, foregroundColor: Colors.white),
                        onPressed: () async {
                          final oid = inTransit.first.orderId;
                          state.updateOrderStatus(oid, 'DELIVERED');
                          try {
                            final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 5)));
                            await dio.patch('${AppConfig.baseUrl}/orders/$oid/status', data: {'status': 'DELIVERED'});
                          } catch (_) {}
                          await _fetchInTransit();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text("Order marked DELIVERED!"), backgroundColor: AppColors.primaryGreen),
                            );
                          }
                        },
                        child: const Center(child: Text("Confirm Delivery & Handover")),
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

// ----------------------------------------------------
// Tab 3: Delivery Earnings (14% Logistics Share)
// ----------------------------------------------------
class DeliveryEarningsTab extends StatefulWidget {
  const DeliveryEarningsTab({super.key});

  @override
  State<DeliveryEarningsTab> createState() => _DeliveryEarningsTabState();
}

class _DeliveryEarningsTabState extends State<DeliveryEarningsTab> {
  List<Map<String, dynamic>> _backendDelivered = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadDeliveredHistory();
  }

  Future<void> _loadDeliveredHistory() async {
    setState(() => _loading = true);
    try {
      final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 5)));
      final res = await dio.get('${AppConfig.baseUrl}/orders');
      if (res.statusCode == 200 && res.data is Map && res.data['orders'] is List) {
        final raw = res.data['orders'] as List;
        final delivered = raw
            .where((o) => o is Map && (o['status']?.toString().toUpperCase() == 'DELIVERED'))
            .map<Map<String, dynamic>>((o) => Map<String, dynamic>.from(o as Map))
            .toList();
        if (mounted) setState(() => _backendDelivered = delivered);
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = PlatformState();
    final localDelivered = state.allOrders.where((o) => o.status == 'DELIVERED').toList();
    final seenIds = localDelivered.map((o) => o.orderId).toSet();
    final extraBackend = _backendDelivered.where((o) => !seenIds.contains(o['order_id']?.toString() ?? '')).toList();

    final double localEarnings = state.getDeliveryTotalEarnings();
    final double backendEarnings = extraBackend.fold<double>(
      0.0,
      (sum, o) => sum + ((o['delivery_payout'] as num?)?.toDouble() ?? (((o['total_amount'] as num?)?.toDouble() ?? 0.0) * 0.14)),
    );
    final earnings = localEarnings + backendEarnings;
    final completedTrips = localDelivered.length + extraBackend.length;

    return RefreshIndicator(
      onRefresh: _loadDeliveredHistory,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text("Logistics Earnings & Escrow", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                IconButton(
                  onPressed: _loading ? null : _loadDeliveredHistory,
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Refresh History',
                ),
              ],
            ),
            const SizedBox(height: 15),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.mintLight,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.primaryGreen.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Total 14% Logistics Payout", style: TextStyle(fontSize: 13, color: Colors.grey)),
                  const SizedBox(height: 4),
                  Text("₹${earnings.toStringAsFixed(2)}", style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: AppColors.primaryGreen)),
                  const SizedBox(height: 8),
                  Text("Settled for $completedTrips cold-corridor delivery trips.", style: const TextStyle(fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Card(
              child: ListTile(
                leading: const Icon(Icons.analytics, color: Colors.green),
                title: const Text("APMC Dynamic Pricing Simulator"),
                subtitle: const Text("View logistics share calculation per km/kg"),
                trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const FairPricingScreen()),
                  );
                },
              ),
            ),
            const SizedBox(height: 20),
            Text("Completed Delivery History ($completedTrips)", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            if (completedTrips == 0)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text("No completed deliveries yet.", style: TextStyle(color: Colors.grey)),
                ),
              )
            else ...[
              ...localDelivered.map((o) => Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: const Icon(Icons.check_circle, color: Colors.green),
                      title: Text("Order #${o.orderId} • ${o.customerName}"),
                      subtitle: Text("${o.deliveryAddress} • ${o.items.map((i) => i.cropName).join(', ')}"),
                      trailing: Text("+₹${o.deliveryPayout.toStringAsFixed(0)}", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
                    ),
                  )),
              ...extraBackend.map((o) {
                final payout = (o['delivery_payout'] as num?)?.toDouble() ?? (((o['total_amount'] as num?)?.toDouble() ?? 0.0) * 0.14);
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: const Icon(Icons.check_circle, color: Colors.green),
                    title: Text("Order #${o['order_id']} • ${o['customer_name'] ?? 'Customer'}"),
                    subtitle: Text("${o['delivery_address'] ?? 'Bengaluru'} • ${o['crop_name'] ?? 'Produce'} (${o['created_at'] ?? 'Recent'})"),
                    trailing: Text("+₹${payout.toStringAsFixed(0)}", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}
