import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:aquaqueu/models/app_user.dart';
import 'package:aquaqueu/services/admin_service.dart';
import 'package:aquaqueu/services/product_service.dart';
import 'package:aquaqueu/customer/product_provider.dart';
import 'package:aquaqueu/admin/admin_dashboard_screen.dart';
import 'package:aquaqueu/admin/admin_delivery_slots_screen.dart';
import 'package:aquaqueu/admin/admin_orders_screen.dart';
import 'package:aquaqueu/admin/admin_products_screen.dart';
import 'package:aquaqueu/admin/admin_profile_screen.dart';

import 'admin_provider.dart';

class AdminShell extends StatefulWidget {
  const AdminShell({
    required this.user,
    required this.adminService,
    required this.productService,
    required this.onLogout,
    this.initialTab = 0,
    super.key,
  });

  final AppUser user;
  final AdminService adminService;
  final ProductService productService;
  final Future<void> Function() onLogout;
  final int initialTab;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  late int _selectedTab = widget.initialTab.clamp(0, 4);
  bool _isLoggingOut = false;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => AdminProvider(
            adminService: widget.adminService,
            adminId: widget.user.uid,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => ProductProvider(widget.productService),
        ),
      ],
      child: Builder(
        builder: (context) {
          final titles = [
            'Dashboard',
            'Orders',
            'Products',
            'Delivery slots',
            'Profile',
          ];
          return Scaffold(
            appBar: AppBar(
              title: Text(titles[_selectedTab]),
              actions: [
                IconButton(
                  tooltip: 'Log out',
                  onPressed: _isLoggingOut
                      ? null
                      : () async {
                          setState(() => _isLoggingOut = true);
                          try {
                            await widget.onLogout();
                          } finally {
                            if (mounted) setState(() => _isLoggingOut = false);
                          }
                        },
                  icon: _isLoggingOut
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.logout),
                ),
              ],
            ),
            body: IndexedStack(
              index: _selectedTab,
              children: [
                const AdminDashboardScreen(),
                const AdminOrdersScreen(),
                const AdminProductsScreen(),
                const AdminDeliverySlotsScreen(),
                AdminProfileScreen(
                  user: widget.user,
                  onLogout: widget.onLogout,
                ),
              ],
            ),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _selectedTab,
              onDestinationSelected: (index) =>
                  setState(() => _selectedTab = index),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  selectedIcon: Icon(Icons.dashboard),
                  label: 'Dashboard',
                ),
                NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined),
                  selectedIcon: Icon(Icons.receipt_long),
                  label: 'Orders',
                ),
                NavigationDestination(
                  icon: Icon(Icons.water_drop_outlined),
                  selectedIcon: Icon(Icons.water_drop),
                  label: 'Products',
                ),
                NavigationDestination(
                  icon: Icon(Icons.schedule_outlined),
                  selectedIcon: Icon(Icons.schedule),
                  label: 'Delivery slots',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Profile',
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
