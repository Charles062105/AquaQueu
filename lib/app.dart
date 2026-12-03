import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:aquaqueu/widgets/app_loading.dart';
import 'package:aquaqueu/admin/admin_provider.dart';
import 'package:aquaqueu/admin/admin_shell.dart';
import 'package:aquaqueu/admin/admin_qr_handover_screen.dart';
import 'package:aquaqueu/admin/admin_transactions_screen.dart';
import 'package:aquaqueu/auth/auth_provider.dart';
import 'package:aquaqueu/auth/forgot_password_screen.dart';
import 'package:aquaqueu/auth/login_screen.dart';
import 'package:aquaqueu/auth/profile_recovery_screen.dart';
import 'package:aquaqueu/auth/registration_screen.dart';
import 'package:aquaqueu/customer/customer_shell.dart';
import 'package:aquaqueu/customer/product_details_screen.dart';
import 'package:aquaqueu/auth/welcome_screen.dart';
import 'package:aquaqueu/customer/order_details_screen.dart';
import 'package:aquaqueu/models/order.dart';
import 'package:aquaqueu/models/product.dart';
import 'package:aquaqueu/services/admin_service.dart';
import 'package:aquaqueu/services/auth_service.dart';
import 'package:aquaqueu/services/order_service.dart';
import 'package:aquaqueu/services/product_service.dart';
import 'package:aquaqueu/services/user_service.dart';
import 'package:aquaqueu/shared.dart';

class AquaQueueApp extends StatelessWidget {
  const AquaQueueApp({
    required this.authService,
    required this.userService,
    required this.productService,
    required this.orderService,
    required this.adminService,
    super.key,
  });

  final AuthService authService;
  final UserService userService;
  final ProductService productService;
  final OrderService orderService;
  final AdminService adminService;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) =>
              AuthProvider(authService: authService, userService: userService),
        ),
        Provider<UserService>.value(value: userService),
        Provider<ProductService>.value(value: productService),
        Provider<OrderService>.value(value: orderService),
        Provider<AdminService>.value(value: adminService),
      ],
      child: MaterialApp(
        title: 'AquaQueue',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: const AuthGate(),
        onUnknownRoute: (_) =>
            MaterialPageRoute<void>(builder: (_) => const UnknownRouteScreen()),
        routes: {
          AppRoutes.splash: (_) => const WelcomeScreen(),
          AppRoutes.login: (context) => LoginScreen(
            onCreateAccount: () =>
                Navigator.of(context).pushNamed(AppRoutes.register),
            onForgotPassword: () =>
                Navigator.of(context).pushNamed(AppRoutes.forgotPassword),
          ),
          AppRoutes.register: (context) => RegistrationScreen(
            onBackToLogin: () => Navigator.of(context).pop(),
          ),
          AppRoutes.forgotPassword: (context) => const ForgotPasswordScreen(),
          AppRoutes.profileRecovery: (context) => ProfileRecoveryScreen(
            message: 'Your customer profile is missing.',
            canCreateProfile: true,
            onComplete: (fullName, phoneNumber, address) =>
                context.read<AuthProvider>().completeMissingProfile(
                  fullName: fullName,
                  phoneNumber: phoneNumber,
                  address: address,
                ),
            onRetry: context.read<AuthProvider>().reloadProfile,
            onLogout: context.read<AuthProvider>().logout,
          ),
          AppRoutes.home: (_) => const AuthGate(),
          AppRoutes.products: (_) => const AuthGate(initialTab: 1),
          AppRoutes.cart: (_) => const AuthGate(initialTab: 2),
          AppRoutes.checkout: (_) => const AuthGate(initialTab: 2),
          AppRoutes.orders: (_) => const AuthGate(initialTab: 3),
          AppRoutes.profile: (_) => const AuthGate(initialTab: 4),
          AppRoutes.admin: (_) => const AuthGate(adminOnly: true),
          AppRoutes.adminOrders: (_) =>
              const AuthGate(adminOnly: true, initialAdminTab: 1),
          AppRoutes.adminProducts: (_) =>
              const AuthGate(adminOnly: true, initialAdminTab: 2),
        },
        onGenerateRoute: (settings) {
          if (settings.name == AppRoutes.adminTransactions) {
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (routeContext) => ChangeNotifierProvider(
                create: (_) => AdminProvider(
                  adminService: routeContext.read<AdminService>(),
                  adminId: routeContext.read<AuthProvider>().profile?.uid ?? '',
                ),
                child: Scaffold(
                  appBar: AppBar(title: const Text('Transactions')),
                  body: const AdminTransactionsScreen(),
                ),
              ),
            );
          }
          if (settings.name == AppRoutes.adminQrHandover) {
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (routeContext) => ChangeNotifierProvider(
                create: (_) => AdminProvider(
                  adminService: routeContext.read<AdminService>(),
                  adminId: routeContext.read<AuthProvider>().profile?.uid ?? '',
                ),
                child: const AdminQrHandoverScreen(),
              ),
            );
          }
          if (settings.name == AppRoutes.productDetails) {
            final arguments = settings.arguments;
            if (arguments is ProductDetailsRouteArguments) {
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => ProductDetailsScreen(
                  product: arguments.product,
                  onAddToCart: arguments.onAddToCart,
                  onCheckout: arguments.onCheckout,
                ),
              );
            }
          }
          if (settings.name == AppRoutes.orderDetails) {
            final arguments = settings.arguments;
            if (arguments is OrderDetailsRouteArguments) {
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (routeContext) => OrderDetailsScreen(
                  order: arguments.order,
                  orderService: routeContext.read<OrderService>(),
                  customerId: routeContext.read<AuthProvider>().profile?.uid,
                ),
              );
            }
          }
          return null;
        },
      ),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({
    this.initialTab = 0,
    this.adminOnly = false,
    this.initialAdminTab = 0,
    super.key,
  });

  final int initialTab;
  final bool adminOnly;
  final int initialAdminTab;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.isLoading) {
      return const Scaffold(
        body: AppLoadingIndicator.fullScreen(
          message: 'Checking your account...',
        ),
      );
    }
    if (!auth.isAuthenticated) {
      return LoginScreen(
        onCreateAccount: () =>
            Navigator.of(context).pushNamed(AppRoutes.register),
      );
    }
    if (auth.profileError != null) {
      if (auth.profileNeedsRecovery) {
        return ProfileRecoveryScreen(
          message: auth.profileError!,
          canCreateProfile: true,
          onComplete: (fullName, phoneNumber, address) =>
              auth.completeMissingProfile(
                fullName: fullName,
                phoneNumber: phoneNumber,
                address: address,
              ),
          onRetry: auth.reloadProfile,
          onLogout: auth.logout,
        );
      }
      return ProfileRecoveryScreen(
        message: auth.profileError!,
        canCreateProfile: false,
        onComplete: (_, _, _) async => false,
        onRetry: auth.reloadProfile,
        onLogout: auth.logout,
      );
    }
    final profile = auth.profile;
    if (profile == null) {
      return const Scaffold(
        body: AppLoadingIndicator.fullScreen(
          message: 'Loading your customer profile...',
        ),
      );
    }
    if (profile.role == 'admin') {
      return AdminShell(
        user: profile,
        adminService: context.read<AdminService>(),
        productService: context.read<ProductService>(),
        onLogout: auth.logout,
        initialTab: initialAdminTab,
      );
    }
    return CustomerShell(
      user: profile,
      initialTab: adminOnly ? 0 : initialTab,
      productService: context.read<ProductService>(),
      orderService: context.read<OrderService>(),
    );
  }
}

abstract final class AppRoutes {
  static const splash = '/splash';
  static const login = '/login';
  static const register = '/register';
  static const forgotPassword = '/forgot-password';
  static const profileRecovery = '/profile-recovery';
  static const home = '/home';
  static const products = '/products';
  static const productDetails = '/product-details';
  static const cart = '/cart';
  static const checkout = '/checkout';
  static const orders = '/orders';
  static const orderDetails = '/order-details';
  static const profile = '/profile';
  static const admin = '/admin';
  static const adminOrders = '/admin/orders';
  static const adminProducts = '/admin/products';
  static const notifications = '/notifications';
  static const adminTransactions = '/admin/transactions';
  static const adminQrHandover = '/admin/qr-handover';
}

class ProductDetailsRouteArguments {
  const ProductDetailsRouteArguments({
    required this.product,
    required this.onAddToCart,
    required this.onCheckout,
  });

  final Product product;
  final bool Function(int quantity) onAddToCart;
  final VoidCallback onCheckout;
}

class OrderDetailsRouteArguments {
  const OrderDetailsRouteArguments(this.order);

  final Order order;
}

class UnknownRouteScreen extends StatelessWidget {
  const UnknownRouteScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Page not found')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.large),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('This page is unavailable.'),
              const SizedBox(height: AppSpacing.medium),
              FilledButton(
                onPressed: () =>
                    Navigator.of(context).popUntil((route) => route.isFirst),
                child: const Text('Return to AquaQueue'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

abstract final class AppTheme {
  static final ThemeData light = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      onPrimary: AppColors.white,
      secondary: AppColors.secondary,
      onSecondary: AppColors.text,
      surface: AppColors.white,
      onSurface: AppColors.text,
      error: AppColors.error,
      onError: AppColors.white,
    ),
    scaffoldBackgroundColor: AppColors.background,
    textTheme: const TextTheme(
      displaySmall: TextStyle(
        color: AppColors.text,
        fontSize: 36,
        fontWeight: FontWeight.w700,
        height: 1.15,
        letterSpacing: -0.8,
      ),
      headlineSmall: TextStyle(
        color: AppColors.text,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: 1.25,
      ),
      titleLarge: TextStyle(
        color: AppColors.text,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 1.3,
      ),
      titleMedium: TextStyle(
        color: AppColors.text,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.4,
      ),
      bodyLarge: TextStyle(color: AppColors.text, fontSize: 16, height: 1.5),
      bodyMedium: TextStyle(
        color: AppColors.secondaryText,
        fontSize: 14,
        height: 1.5,
      ),
      bodySmall: TextStyle(
        color: AppColors.secondaryText,
        fontSize: 12,
        height: 1.4,
      ),
      labelLarge: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      labelMedium: TextStyle(
        color: AppColors.secondaryText,
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.text,
      centerTitle: false,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.white,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.medium,
        vertical: AppSpacing.medium,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMedium),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMedium),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMedium),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMedium),
        borderSide: const BorderSide(color: AppColors.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMedium),
        borderSide: const BorderSide(color: AppColors.error, width: 1.5),
      ),
      labelStyle: const TextStyle(color: AppColors.secondaryText),
      hintStyle: const TextStyle(color: AppColors.secondaryText),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.white,
        disabledBackgroundColor: AppColors.border,
        disabledForegroundColor: AppColors.secondaryText,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.large,
          vertical: AppSpacing.small,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMedium),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.large,
          vertical: AppSpacing.small,
        ),
        side: const BorderSide(color: AppColors.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMedium),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.medium),
      ),
    ),
    cardTheme: CardThemeData(
      color: AppColors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLarge),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.white,
      indicatorColor: AppColors.secondary.withValues(alpha: 0.45),
      labelTextStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
      height: 72,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.white,
      selectedColor: AppColors.secondary.withValues(alpha: 0.55),
      side: const BorderSide(color: AppColors.border),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLarge),
      ),
      labelStyle: const TextStyle(color: AppColors.text),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.small),
    ),
  );
}
