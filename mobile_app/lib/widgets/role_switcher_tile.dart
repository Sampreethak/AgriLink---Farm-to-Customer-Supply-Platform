import 'package:flutter/material.dart';
import '../core/colors.dart';
import '../services/auth_service.dart';
import '../services/platform_state.dart';
import '../screens/customer/customer_dashboard.dart';
import '../screens/farmer/farmer_dashboard.dart';
import '../screens/aggregator/aggregator_dashboard.dart';
import '../screens/delivery/delivery_dashboard.dart';

class RoleSwitcherTile extends StatefulWidget {
  const RoleSwitcherTile({super.key});

  @override
  State<RoleSwitcherTile> createState() => _RoleSwitcherTileState();
}

class _RoleSwitcherTileState extends State<RoleSwitcherTile> {
  bool _isSwitching = false;

  static const List<Map<String, dynamic>> _roles = [
    {
      'key': 'customer',
      'label': 'Customer',
      'desc': 'Buy fresh farm produce directly from growers',
      'icon': Icons.shopping_basket,
      'color': Colors.teal,
    },
    {
      'key': 'farmer',
      'label': 'Farmer',
      'desc': 'Sell crops, check mandi pricing & voice assistant',
      'icon': Icons.agriculture,
      'color': Colors.green,
    },
    {
      'key': 'aggregator',
      'label': 'Aggregator',
      'desc': 'SHG collection point & quality grade sorting hub',
      'icon': Icons.warehouse,
      'color': Colors.orange,
    },
    {
      'key': 'delivery',
      'label': 'Delivery Partner',
      'desc': 'Deliver orders & manage logistics corridor',
      'icon': Icons.local_shipping,
      'color': Colors.blue,
    },
  ];

  void _navigateToRoleDashboard(String role) {
    Widget target;
    switch (AuthService.normalizeRole(role)) {
      case 'farmer':
        target = const FarmerDashboard();
        break;
      case 'aggregator':
        target = const AggregatorDashboard();
        break;
      case 'delivery':
        target = const DeliveryDashboard();
        break;
      case 'customer':
      default:
        target = const CustomerDashboard();
        break;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => target),
      (route) => false,
    );
  }

  Future<void> _openRoleChangeDialog() async {
    final currentRole = AuthService.normalizeRole(
      PlatformState().currentUser?.role ?? 'customer',
    );

    final selectedRole = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Change Account Role'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Current role: ${currentRole.toUpperCase()}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              ..._roles.map((r) {
                final key = r['key'] as String;
                final isCurrent = key == currentRole;
                final color = r['color'] as Color;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  elevation: 0,
                  color: isCurrent
                      ? color.withValues(alpha: 0.14)
                      : Colors.grey.shade50,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: isCurrent ? color : Colors.grey.shade300,
                    ),
                  ),
                  child: ListTile(
                    leading: Icon(r['icon'] as IconData, color: color),
                    title: Text(
                      r['label'] as String,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      r['desc'] as String,
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: isCurrent
                        ? Chip(
                            label: const Text(
                              'Active',
                              style: TextStyle(fontSize: 11, color: Colors.white),
                            ),
                            backgroundColor: color,
                            padding: EdgeInsets.zero,
                          )
                        : const Icon(Icons.arrow_forward_ios, size: 14),
                    onTap: isCurrent ? null : () => Navigator.pop(ctx, key),
                  ),
                );
              }),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );

    if (selectedRole == null || selectedRole == currentRole || !mounted) return;

    setState(() => _isSwitching = true);
    try {
      final updated = await AuthService().changeUserRole(selectedRole);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Account role updated to ${updated.role.toUpperCase()}. Opening dashboard...',
          ),
          backgroundColor: AppColors.success,
        ),
      );
      _navigateToRoleDashboard(updated.role);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not change role: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSwitching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentRole = AuthService.normalizeRole(
      PlatformState().currentUser?.role ?? 'customer',
    );
    return ListTile(
      leading: const Icon(Icons.swap_horiz, color: AppColors.lightGreenPrimary),
      title: const Text('Change Account Role'),
      subtitle: Text('Current: ${currentRole.toUpperCase()} • Switch dashboard'),
      trailing: _isSwitching
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.arrow_forward_ios, size: 16),
      onTap: _isSwitching ? null : _openRoleChangeDialog,
    );
  }
}

class DashboardSettingsScreen extends StatelessWidget {
  final String dashboardName;
  const DashboardSettingsScreen({super.key, required this.dashboardName});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('$dashboardName Settings')),
      body: ListView(
        children: const [
          RoleSwitcherTile(),
          Divider(),
          ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('About AgriLink'),
            subtitle: Text('Role changes are saved to your account profile'),
          ),
        ],
      ),
    );
  }
}
