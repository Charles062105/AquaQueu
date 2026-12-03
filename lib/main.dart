import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'firebase_options.dart';
import 'services/auth_service.dart';
import 'services/firestore_admin_service.dart';
import 'services/firestore_order_service.dart';
import 'services/product_service.dart';
import 'services/user_service.dart';

const _emulatorFirebaseOptions = FirebaseOptions(
  apiKey: 'fake-api-key',
  appId: '1:1234567890:android:emulator',
  messagingSenderId: '1234567890',
  projectId: 'demo-aquaqueue',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const useEmulators = bool.fromEnvironment('AQUAQUEUE_USE_FIREBASE_EMULATORS');
  if (useEmulators && !kDebugMode) {
    throw StateError('Firebase emulators may only be used in debug builds.');
  }
  final firebaseApp = await _initializeFirebase(useEmulators: useEmulators);
  final auth = FirebaseAuth.instanceFor(app: firebaseApp);
  final firestore = FirebaseFirestore.instanceFor(app: firebaseApp);
  if (useEmulators) {
    await auth.useAuthEmulator('10.0.2.2', 9099);
    firestore.useFirestoreEmulator('10.0.2.2', 8080);
  }
  await FirebaseMessaging.instance.requestPermission(
    alert: true,
    badge: true,
    sound: true,
  );
  final userService = FirestoreUserService(firestore: firestore);
  runApp(
    AquaQueueApp(
      authService: FirebaseAuthService(auth: auth, userService: userService),
      userService: userService,
      productService: FirestoreProductService(firestore: firestore),
      orderService: FirestoreOrderService(firestore: firestore),
      adminService: FirestoreAdminService(firestore: firestore),
    ),
  );
}

Future<FirebaseApp> _initializeFirebase({required bool useEmulators}) async {
  final appName = useEmulators ? null : defaultFirebaseAppName;
  final options = useEmulators
      ? _emulatorFirebaseOptions
      : DefaultFirebaseOptions.currentPlatform;

  try {
    return appName == null ? Firebase.app() : Firebase.app(appName);
  } on FirebaseException catch (error) {
    if (error.code != 'no-app') rethrow;
  }

  try {
    return await Firebase.initializeApp(name: appName, options: options);
  } on FirebaseException catch (error) {
    if (error.code != 'duplicate-app') rethrow;
    return appName == null ? Firebase.app() : Firebase.app(appName);
  }
}
