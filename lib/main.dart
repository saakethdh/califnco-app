import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'data/products.dart';
import 'firebase_options.dart';

const Color primaryBlue = Color(0xFF0878C9);

final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

// =====================================================
// FIREBASE CLOUD MESSAGING
// =====================================================

// Handles notifications when the app is in the background.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  debugPrint('Background notification: ${message.messageId}');
}

// Saves the FCM token to Firestore.
Future<void> saveFCMToken(String token) async {
  final user = FirebaseAuth.instance.currentUser;

  if (user == null) {
    debugPrint('FCM token not saved: No authenticated user.');
    return;
  }

  try {
    await FirebaseFirestore.instance.collection('fcmTokens').doc(user.uid).set({
      'token': token,
      'platform': 'android',
      'updatedAt': FieldValue.serverTimestamp(),
    });

    debugPrint('FCM token successfully saved to Firestore.');
  } on FirebaseException catch (e) {
    debugPrint('FCM token Firestore error: ${e.message ?? e.code}');
  } catch (e) {
    debugPrint('Unable to save FCM token: $e');
  }
}

// Initializes Firebase Cloud Messaging.
Future<void> initializeNotifications() async {
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  final messaging = FirebaseMessaging.instance;

  final settings = await messaging.requestPermission(
    alert: true,
    badge: true,
    sound: true,
  );

  debugPrint('Notification permission: ${settings.authorizationStatus}');

  // Get and save the current FCM token.
  try {
    final token = await messaging.getToken();

    if (token != null && token.isNotEmpty) {
      debugPrint('FCM token generated successfully.');
      await saveFCMToken(token);
    } else {
      debugPrint('FCM token is not available yet.');
    }
  } catch (e) {
    debugPrint('Unable to get FCM token: $e');
  }

  // Save the token whenever Firebase refreshes it.
  messaging.onTokenRefresh.listen((newToken) async {
    debugPrint('FCM token refreshed.');
    await saveFCMToken(newToken);
  });

  // Handles notifications received while the app is open.
  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    final notification = message.notification;

    if (notification != null) {
      scaffoldMessengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text(notification.title ?? 'Califnco Notification'),
          duration: const Duration(seconds: 5),
        ),
      );
    }

    debugPrint('Foreground notification received.');
  });

  // Handles a notification tapped when the app is in the background.
  FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
    debugPrint('Notification opened: ${message.messageId}');
  });

  // Handles a notification that opened the app from a terminated state.
  final initialMessage = await messaging.getInitialMessage();

  if (initialMessage != null) {
    debugPrint('App opened from notification: ${initialMessage.messageId}');
  }
}

// =====================================================
// MAIN
// =====================================================

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  await FirebaseAuth.instance.signInAnonymously();

  await initializeNotifications();

  runApp(const CalifncoApp());
}

class CalifncoApp extends StatelessWidget {
  const CalifncoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
      title: 'Califnco',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF5F8FC),
        colorScheme: ColorScheme.fromSeed(seedColor: primaryBlue),
        fontFamily: 'Roboto',
      ),
      home: const HomePage(),
    );
  }
}

// =====================================================
// HOME PAGE
// =====================================================

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int selectedIndex = 0;
  String selectedCategory = 'All';
  String searchQuery = '';

  final Map<String, int> cartItems = {};

  bool isPlacingOrder = false;
  bool isCustomerMode = false;

  final List<String> categories = [
    'All',
    'Purifiers',
    'Filters',
    'Parts',
    'Accessories',
  ];

  int get cartCount =>
      cartItems.values.fold(0, (sum, quantity) => sum + quantity);

  double cartTotalFor(bool isDealer) {
    double total = 0;

    for (final entry in cartItems.entries) {
      final product = products.firstWhere((product) => product.id == entry.key);
      final price = isDealer ? product.dealerPrice : product.price;
      total += price * entry.value;
    }

    return total;
  }

  List<Product> get filteredProducts {
    return products.where((product) {
      final matchesCategory =
          selectedCategory == 'All' || product.category == selectedCategory;

      final query = searchQuery.toLowerCase();

      final matchesSearch =
          product.name.toLowerCase().contains(query) ||
          product.description.toLowerCase().contains(query) ||
          product.category.toLowerCase().contains(query);

      return matchesCategory && matchesSearch;
    }).toList();
  }

  void addToCart(Product product, bool isDealer) {
    final quantity = isDealer ? product.minimumBulkQuantity : 1;

    setState(() {
      cartItems[product.id] = (cartItems[product.id] ?? 0) + quantity;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isDealer
              ? '$quantity units of ${product.name} added to bulk order'
              : '${product.name} added to cart',
        ),
      ),
    );
  }

  void increaseQuantity(String productId, bool isDealer) {
    final product = products.firstWhere((product) => product.id == productId);

    final increment = isDealer ? product.minimumBulkQuantity : 1;

    setState(() {
      cartItems[productId] = (cartItems[productId] ?? 0) + increment;
    });
  }

  void decreaseQuantity(String productId, bool isDealer) {
    final product = products.firstWhere((product) => product.id == productId);

    final decrement = isDealer ? product.minimumBulkQuantity : 1;

    final quantity = cartItems[productId] ?? 0;

    setState(() {
      if (quantity <= decrement) {
        cartItems.remove(productId);
      } else {
        cartItems[productId] = quantity - decrement;
      }
    });
  }

  Future<void> placeOrder({required bool isDealer, String? dealerId}) async {
    if (cartItems.isEmpty || isPlacingOrder) return;

    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Please sign in first.')));
      return;
    }

    if (isDealer) {
      for (final entry in cartItems.entries) {
        final product = products.firstWhere((p) => p.id == entry.key);

        if (entry.value < product.minimumBulkQuantity ||
            entry.value % product.minimumBulkQuantity != 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${product.name} must be ordered in multiples of '
                '${product.minimumBulkQuantity}.',
              ),
            ),
          );
          return;
        }
      }
    }

    setState(() => isPlacingOrder = true);

    try {
      if (isDealer) {
        if (dealerId == null) {
          throw Exception('Dealer approval could not be verified.');
        }

        final dealer = await FirebaseFirestore.instance
            .collection('dealers')
            .doc(dealerId)
            .get();

        if (!dealer.exists ||
            dealer.data()?['userId'] != user.uid ||
            dealer.data()?['status'] != 'Approved') {
          throw Exception('Your dealer account is not approved.');
        }
      }

      final orderItems = cartItems.entries.map((entry) {
        final product = products.firstWhere((p) => p.id == entry.key);

        final price = isDealer ? product.dealerPrice : product.price;

        return {
          'productId': product.id,
          'productName': product.name,
          'price': price,
          'retailPrice': product.price,
          'quantity': entry.value,
          'subtotal': price * entry.value,
        };
      }).toList();

      final orderData = <String, dynamic>{
        'userId': user.uid,
        'accountType': isDealer ? 'Dealer' : 'Customer',
        'orderType': isDealer ? 'dealer_bulk' : 'customer',
        'items': orderItems,
        'totalAmount': cartTotalFor(isDealer),
        'status': 'Pending',
        'createdAt': FieldValue.serverTimestamp(),
      };

      if (isDealer) {
        orderData['dealerId'] = dealerId;
        orderData['minimumBulkQuantity'] = 5;
      }

      final order = await FirebaseFirestore.instance
          .collection('orders')
          .add(orderData);

      if (!mounted) return;

      setState(() {
        cartItems.clear();
        selectedIndex = 0;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Order placed successfully! ID: ${order.id}'),
          duration: const Duration(seconds: 4),
        ),
      );
    } on FirebaseException catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Firebase error: ${e.message ?? e.code}')),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Order error: $e')));
    } finally {
      if (mounted) {
        setState(() => isPlacingOrder = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('dealers')
          .where('userId', isEqualTo: user.uid)
          .snapshots(),
      builder: (context, snapshot) {
        bool isApprovedDealer = false;
        String dealerStatus = 'Not registered';
        String? dealerId;

        if (snapshot.hasData) {
          for (final dealer in snapshot.data!.docs) {
            final status = dealer.data()['status']?.toString() ?? 'Pending';

            if (status == 'Approved') {
              isApprovedDealer = true;
              dealerStatus = 'Approved';
              dealerId = dealer.id;
              break;
            }

            if (status == 'Pending') {
              dealerStatus = 'Pending';
            } else if (status == 'Rejected' &&
                dealerStatus == 'Not registered') {
              dealerStatus = 'Rejected';
            }
          }
        }

        final showDealerMode = isApprovedDealer && !isCustomerMode;

        return Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            title: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CALIFNCO',
                  style: TextStyle(
                    color: primaryBlue,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                  ),
                ),
                Text(
                  'PURE WATER. BETTER LIFE.',
                  style: TextStyle(
                    color: Colors.black54,
                    fontSize: 9,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
            actions: [
              Stack(
                children: [
                  IconButton(
                    onPressed: () {
                      setState(() => selectedIndex = 2);
                    },
                    icon: const Icon(Icons.shopping_cart_outlined),
                  ),
                  if (cartCount > 0)
                    Positioned(
                      right: 5,
                      top: 5,
                      child: CircleAvatar(
                        radius: 9,
                        backgroundColor: Colors.red,
                        child: Text(
                          '$cartCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: snapshot.connectionState == ConnectionState.waiting
              ? const Center(child: CircularProgressIndicator())
              : snapshot.hasError
              ? const Center(child: Text('Unable to check dealer status.'))
              : selectedIndex == 2
              ? buildCartScreen(showDealerMode, dealerId)
              : selectedIndex == 3
              ? buildProfileScreen(dealerStatus, isApprovedDealer)
              : buildShoppingScreen(showDealerMode),
          bottomNavigationBar: NavigationBar(
            selectedIndex: selectedIndex,
            onDestinationSelected: (index) {
              setState(() => selectedIndex = index);
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.grid_view_outlined),
                label: 'Products',
              ),
              NavigationDestination(
                icon: Icon(Icons.shopping_cart_outlined),
                label: 'Cart',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline),
                label: 'Profile',
              ),
            ],
          ),
        );
      },
    );
  }

  // =====================================================
  // HOME AND PRODUCTS
  // =====================================================

  Widget buildShoppingScreen(bool isDealer) {
    final displayedProducts = filteredProducts;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            onChanged: (value) {
              setState(() => searchQuery = value);
            },
            decoration: InputDecoration(
              hintText: 'Search water purifiers...',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (isDealer)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFE1F2FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Approved Dealer Account - Wholesale Prices Active',
                style: TextStyle(
                  color: Color(0xFF064C91),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          if (!isDealer && isCustomerMode)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Customer Mode - Retail Shopping Active',
                style: TextStyle(
                  color: Colors.green,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0878C9), Color(0xFF064C91)],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PURE WATER,\nHEALTHIER YOU.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                    height: 1.3,
                  ),
                ),
                SizedBox(height: 10),
                Text(
                  'Discover advanced water purification systems.',
                  style: TextStyle(color: Colors.white70),
                ),
                SizedBox(height: 15),
                Text(
                  'EXPLORE PRODUCTS  →',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 25),
          const Text(
            'Shop by Category',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = categories[index];
                final selected = selectedCategory == category;

                return ChoiceChip(
                  label: Text(category),
                  selected: selected,
                  onSelected: (_) {
                    setState(() => selectedCategory = category);
                  },
                  selectedColor: primaryBlue,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : Colors.black87,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 25),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Featured Products',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              Text(
                '${displayedProducts.length} products',
                style: const TextStyle(
                  color: primaryBlue,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          if (displayedProducts.isEmpty)
            const Center(child: Text('No products found.'))
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: displayedProducts.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.62,
              ),
              itemBuilder: (context, index) {
                final product = displayedProducts[index];
                final price = isDealer ? product.dealerPrice : product.price;

                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE1F2FF),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: product.imageUrl.isNotEmpty
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.network(
                                    product.imageUrl,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const Icon(
                                      Icons.water_drop,
                                      size: 65,
                                      color: primaryBlue,
                                    ),
                                  ),
                                )
                              : const Icon(
                                  Icons.water_drop,
                                  size: 65,
                                  color: primaryBlue,
                                ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        product.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.black54,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 7),
                      if (isDealer)
                        Text(
                          'Retail: ₹${product.price.toStringAsFixed(0)}',
                          style: const TextStyle(
                            color: Colors.black54,
                            fontSize: 11,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      Text(
                        '₹${price.toStringAsFixed(0)}',
                        style: const TextStyle(
                          color: primaryBlue,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (isDealer)
                        const Text(
                          'Dealer wholesale price',
                          style: TextStyle(
                            color: Colors.green,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => addToCart(product, isDealer),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 9),
                          ),
                          child: Text(
                            isDealer
                                ? 'Add ${product.minimumBulkQuantity} Units'
                                : 'Add to Cart',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  // =====================================================
  // CART
  // =====================================================

  Widget buildCartScreen(bool isDealer, String? dealerId) {
    final cartProducts = products
        .where((product) => cartItems.containsKey(product.id))
        .toList();

    if (cartProducts.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.shopping_cart_outlined, size: 85, color: Colors.grey),
            SizedBox(height: 15),
            Text(
              'Your cart is empty!',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            Text('Add some products to get started.'),
          ],
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                isDealer ? 'Dealer Bulk Order' : 'My Shopping Cart',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (isDealer)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Minimum 5 units per product. Quantities change in multiples of 5.',
                    style: TextStyle(color: primaryBlue, fontSize: 12),
                  ),
                ),
              const SizedBox(height: 15),
              ...cartProducts.map((product) {
                final quantity = cartItems[product.id] ?? 0;
                final price = isDealer ? product.dealerPrice : product.price;

                return Card(
                  color: Colors.white,
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Container(
                          width: 65,
                          height: 65,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE1F2FF),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.water_drop,
                            size: 40,
                            color: primaryBlue,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                product.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '₹${price.toStringAsFixed(0)} each',
                                style: const TextStyle(color: primaryBlue),
                              ),
                              Row(
                                children: [
                                  IconButton(
                                    onPressed: () =>
                                        decreaseQuantity(product.id, isDealer),
                                    icon: const Icon(
                                      Icons.remove_circle_outline,
                                    ),
                                  ),
                                  Text(
                                    '$quantity',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () =>
                                        increaseQuantity(product.id, isDealer),
                                    icon: const Icon(
                                      Icons.add_circle_outline,
                                      color: primaryBlue,
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                'Subtotal: ₹${(price * quantity).toStringAsFixed(2)}',
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () {
                            setState(() => cartItems.remove(product.id));
                          },
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.all(20),
          color: Colors.white,
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Total Amount',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '₹${cartTotalFor(isDealer).toStringAsFixed(2)}',
                      style: const TextStyle(
                        color: primaryBlue,
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 15),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: isPlacingOrder
                        ? null
                        : () => placeOrder(
                            isDealer: isDealer,
                            dealerId: dealerId,
                          ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                    ),
                    child: Text(
                      isPlacingOrder
                          ? 'Placing Order...'
                          : isDealer
                          ? 'Place Bulk Order'
                          : 'Proceed to Checkout',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // =====================================================
  // PROFILE
  // =====================================================

  Widget buildProfileScreen(String dealerStatus, bool isApprovedDealer) {
    final isApproved = dealerStatus == 'Approved';
    final isPending = dealerStatus == 'Pending';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Icon(Icons.person_outline, size: 80, color: primaryBlue),
          const SizedBox(height: 12),
          const Text(
            'My Profile',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          const Text('Welcome to Califnco!'),
          const SizedBox(height: 20),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  isApproved ? Icons.verified : Icons.business,
                  color: primaryBlue,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Dealer Account Status',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        dealerStatus,
                        style: TextStyle(
                          color: isApproved
                              ? Colors.green
                              : isPending
                              ? Colors.orange
                              : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 15),
          _profileButton(
            icon: Icons.receipt_long,
            label: 'My Order History',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const OrderHistoryPage()),
              );
            },
          ),
          if (isApprovedDealer) ...[
            const SizedBox(height: 15),
            _profileButton(
              icon: Icons.swap_horiz,
              label: isCustomerMode
                  ? 'Switch to Dealer Mode'
                  : 'Switch to Customer Mode',
              onPressed: () {
                setState(() {
                  isCustomerMode = !isCustomerMode;
                  cartItems.clear();
                  selectedIndex = 0;
                });

                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      isCustomerMode
                          ? 'Customer Mode activated'
                          : 'Dealer Mode activated',
                    ),
                  ),
                );
              },
              color: Colors.orange,
            ),
          ],
          if (!isApproved && !isPending) ...[
            const SizedBox(height: 15),
            _profileButton(
              icon: Icons.business,
              label: 'Register as a Dealer',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const DealerRegistrationPage(),
                  ),
                );
              },
            ),
          ],
          if (isPending)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Your dealer application is awaiting admin approval.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.orange),
              ),
            ),
          if (isApproved)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Your dealer account is approved. Wholesale prices and bulk ordering are available.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.green),
              ),
            ),
          const SizedBox(height: 15),
          _profileButton(
            icon: Icons.build_circle_outlined,
            label: 'Book a Service',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ServiceBookingPage()),
              );
            },
            outlined: true,
          ),
          const SizedBox(height: 15),
          _profileButton(
            icon: Icons.history,
            label: 'My Service Requests',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ServiceHistoryPage()),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _profileButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    Color color = primaryBlue,
    bool outlined = false,
  }) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: outlined ? Colors.white : color,
          foregroundColor: outlined ? primaryBlue : Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
        ),
      ),
    );
  }
}

// =====================================================
// ORDER HISTORY
// =====================================================

class OrderHistoryPage extends StatelessWidget {
  const OrderHistoryPage({super.key});

  String formatDate(dynamic timestamp) {
    if (timestamp is! Timestamp) return 'Date unavailable';

    final date = timestamp.toDate();

    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  Color statusColor(String status) {
    switch (status) {
      case 'Delivered':
        return Colors.green;
      case 'Cancelled':
        return Colors.red;
      case 'Shipped':
        return Colors.blue;
      case 'Processing':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('My Order History')),
        body: const Center(child: Text('Please sign in.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Order History'),
        backgroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('orders')
            .where('userId', isEqualTo: user.uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text('Unable to load orders: ${snapshot.error}'),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final orders = snapshot.data?.docs.toList() ?? [];

          orders.sort((a, b) {
            final dateA = a.data()['createdAt'];
            final dateB = b.data()['createdAt'];

            final timeA = dateA is Timestamp ? dateA.millisecondsSinceEpoch : 0;
            final timeB = dateB is Timestamp ? dateB.millisecondsSinceEpoch : 0;

            return timeB.compareTo(timeA);
          });

          if (orders.isEmpty) {
            return const Center(child: Text('No orders yet!'));
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'My Orders (${orders.length})',
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 15),
              ...orders.map((order) {
                final data = order.data();
                final items = data['items'] is List
                    ? data['items'] as List
                    : [];

                final status = data['status']?.toString() ?? 'Pending';

                final total = data['totalAmount'] is num
                    ? (data['totalAmount'] as num).toDouble()
                    : 0.0;

                final isDealerOrder = data['orderType'] == 'dealer_bulk';

                return Card(
                  color: Colors.white,
                  margin: const EdgeInsets.only(bottom: 15),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Order ID'),
                        SelectableText(
                          order.id,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          isDealerOrder
                              ? 'Dealer Bulk Order'
                              : 'Customer Order',
                          style: const TextStyle(
                            color: primaryBlue,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text('Date: ${formatDate(data['createdAt'])}'),
                        const Divider(height: 24),
                        const Text(
                          'Products',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        ...items.map((item) {
                          if (item is! Map) {
                            return const SizedBox.shrink();
                          }

                          final name =
                              item['productName']?.toString() ?? 'Product';
                          final quantity = item['quantity'] is num
                              ? (item['quantity'] as num).toInt()
                              : 0;
                          final price = item['price'] is num
                              ? (item['price'] as num).toDouble()
                              : 0.0;

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(child: Text('$name × $quantity')),
                                Text(
                                  '₹${(price * quantity).toStringAsFixed(0)}',
                                ),
                              ],
                            ),
                          );
                        }),
                        const Divider(height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Total Amount',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            Text(
                              '₹${total.toStringAsFixed(2)}',
                              style: const TextStyle(
                                color: primaryBlue,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Order Status',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            _statusBadge(status, statusColor(status)),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }
}

Widget _statusBadge(String status, Color color) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      status,
      style: TextStyle(color: color, fontWeight: FontWeight.bold),
    ),
  );
}

// =====================================================
// DEALER REGISTRATION
// =====================================================

class DealerRegistrationPage extends StatefulWidget {
  const DealerRegistrationPage({super.key});

  @override
  State<DealerRegistrationPage> createState() => _DealerRegistrationPageState();
}

class _DealerRegistrationPageState extends State<DealerRegistrationPage> {
  final _formKey = GlobalKey<FormState>();

  final businessNameController = TextEditingController();
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final phoneController = TextEditingController();
  final addressController = TextEditingController();

  bool isSubmitting = false;

  @override
  void dispose() {
    businessNameController.dispose();
    nameController.dispose();
    emailController.dispose();
    phoneController.dispose();
    addressController.dispose();
    super.dispose();
  }

  Future<void> submitApplication() async {
    if (!_formKey.currentState!.validate() || isSubmitting) return;

    final user = FirebaseAuth.instance.currentUser;

    if (user == null) return;

    setState(() => isSubmitting = true);

    try {
      await FirebaseFirestore.instance.collection('dealers').add({
        'userId': user.uid,
        'businessName': businessNameController.text.trim(),
        'name': nameController.text.trim(),
        'email': emailController.text.trim(),
        'phone': phoneController.text.trim(),
        'address': addressController.text.trim(),
        'status': 'Pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      await showDialog(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Application Submitted!'),
          content: const Text(
            'Your dealer application has been submitted successfully. '
            'Our team will review your application.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('OK'),
            ),
          ],
        ),
      );

      if (mounted) Navigator.pop(context);
    } on FirebaseException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Firebase error: ${e.message ?? e.code}')),
      );
    } finally {
      if (mounted) setState(() => isSubmitting = false);
    }
  }

  Widget buildField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
        validator: (value) {
          if (value == null || value.trim().isEmpty) {
            return 'Please enter $label';
          }

          if (label == 'Email Address' &&
              !RegExp(r'^[^@]+@[^@]+\.[^@]+$').hasMatch(value.trim())) {
            return 'Enter a valid email address';
          }

          return null;
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dealer Registration'),
        backgroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Become a Califnco Dealer',
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Submit your business details to apply for a dealer account.',
              ),
              const SizedBox(height: 25),
              buildField(
                controller: businessNameController,
                label: 'Business Name',
                icon: Icons.business,
              ),
              buildField(
                controller: nameController,
                label: 'Contact Person Name',
                icon: Icons.person,
              ),
              buildField(
                controller: emailController,
                label: 'Email Address',
                icon: Icons.email,
                keyboardType: TextInputType.emailAddress,
              ),
              buildField(
                controller: phoneController,
                label: 'Phone Number',
                icon: Icons.phone,
                keyboardType: TextInputType.phone,
              ),
              buildField(
                controller: addressController,
                label: 'Business Address',
                icon: Icons.location_on,
                maxLines: 3,
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: isSubmitting ? null : submitApplication,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: Text(
                    isSubmitting
                        ? 'Submitting Application...'
                        : 'Submit Dealer Application',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =====================================================
// SERVICE BOOKING
// =====================================================

class ServiceBookingPage extends StatefulWidget {
  const ServiceBookingPage({super.key});

  @override
  State<ServiceBookingPage> createState() => _ServiceBookingPageState();
}

class _ServiceBookingPageState extends State<ServiceBookingPage> {
  final _formKey = GlobalKey<FormState>();

  final nameController = TextEditingController();
  final phoneController = TextEditingController();
  final productController = TextEditingController();
  final issueController = TextEditingController();

  DateTime? selectedDate;
  bool isSubmitting = false;

  @override
  void dispose() {
    nameController.dispose();
    phoneController.dispose();
    productController.dispose();
    issueController.dispose();
    super.dispose();
  }

  Future<void> selectServiceDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
    );

    if (date != null) {
      setState(() => selectedDate = date);
    }
  }

  Future<void> submitServiceRequest() async {
    if (!_formKey.currentState!.validate()) return;

    if (selectedDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a service date.')),
      );
      return;
    }

    if (isSubmitting) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() => isSubmitting = true);

    try {
      final request = await FirebaseFirestore.instance
          .collection('serviceRequests')
          .add({
            'userId': user.uid,
            'customerName': nameController.text.trim(),
            'phone': phoneController.text.trim(),
            'productModel': productController.text.trim(),
            'issue': issueController.text.trim(),
            'preferredDate':
                '${selectedDate!.year}-'
                '${selectedDate!.month.toString().padLeft(2, '0')}-'
                '${selectedDate!.day.toString().padLeft(2, '0')}',
            'status': 'Pending',
            'createdAt': FieldValue.serverTimestamp(),
          });

      if (!mounted) return;

      await showDialog(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Service Request Submitted!'),
          content: Text(
            'Your service request has been submitted successfully.\n\n'
            'Request ID: ${request.id}\n\n'
            'Our team will contact you shortly.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('OK'),
            ),
          ],
        ),
      );

      if (mounted) Navigator.pop(context);
    } on FirebaseException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Firebase error: ${e.message ?? e.code}')),
      );
    } finally {
      if (mounted) setState(() => isSubmitting = false);
    }
  }

  Widget buildServiceField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
        validator: (value) {
          if (value == null || value.trim().isEmpty) {
            return 'Please enter $label';
          }

          if (label == 'Phone Number' &&
              !RegExp(r'^[0-9]{10}$').hasMatch(value.trim())) {
            return 'Enter a valid 10-digit phone number';
          }

          return null;
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Book a Service'),
        backgroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Request Water Purifier Service',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Fill in your details and our service team will contact you.',
              ),
              const SizedBox(height: 25),
              buildServiceField(
                controller: nameController,
                label: 'Customer Name',
                icon: Icons.person,
              ),
              buildServiceField(
                controller: phoneController,
                label: 'Phone Number',
                icon: Icons.phone,
                keyboardType: TextInputType.phone,
              ),
              buildServiceField(
                controller: productController,
                label: 'Purifier Model',
                icon: Icons.water_drop,
              ),
              buildServiceField(
                controller: issueController,
                label: 'Describe Your Service Issue',
                icon: Icons.description,
                maxLines: 4,
              ),
              const SizedBox(height: 5),
              const Text(
                'Preferred Service Date',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: selectServiceDate,
                  icon: const Icon(Icons.calendar_month),
                  label: Text(
                    selectedDate == null
                        ? 'Choose Service Date'
                        : '${selectedDate!.day}/'
                              '${selectedDate!.month}/'
                              '${selectedDate!.year}',
                  ),
                ),
              ),
              const SizedBox(height: 25),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: isSubmitting ? null : submitServiceRequest,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: Text(
                    isSubmitting
                        ? 'Submitting Request...'
                        : 'Submit Service Request',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =====================================================
// MY SERVICE REQUESTS
// =====================================================

class ServiceHistoryPage extends StatelessWidget {
  const ServiceHistoryPage({super.key});

  Color statusColor(String status) {
    switch (status) {
      case 'Scheduled':
        return Colors.blue;
      case 'In Progress':
        return Colors.orange;
      case 'Completed':
        return Colors.green;
      case 'Cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('My Service Requests')),
        body: const Center(
          child: Text('Please sign in to view your service requests.'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Service Requests'),
        backgroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('serviceRequests')
            .where('userId', isEqualTo: user.uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'Unable to load service requests:\n${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final requests = snapshot.data?.docs.toList() ?? [];

          requests.sort((a, b) {
            final dateA = a.data()['createdAt'];
            final dateB = b.data()['createdAt'];

            final timeA = dateA is Timestamp ? dateA.millisecondsSinceEpoch : 0;
            final timeB = dateB is Timestamp ? dateB.millisecondsSinceEpoch : 0;

            return timeB.compareTo(timeA);
          });

          if (requests.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(25),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.build_circle_outlined,
                      size: 80,
                      color: Colors.grey,
                    ),
                    SizedBox(height: 15),
                    Text(
                      'No service requests yet!',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Your service bookings will appear here.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'My Service Requests (${requests.length})',
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 15),
              ...requests.map((request) {
                final data = request.data();

                final name = data['customerName']?.toString() ?? 'Customer';
                final phone = data['phone']?.toString() ?? 'Not provided';
                final model =
                    data['productModel']?.toString() ?? 'Not provided';
                final issue = data['issue']?.toString() ?? 'Not provided';
                final date =
                    data['preferredDate']?.toString() ?? 'Not provided';
                final status = data['status']?.toString() ?? 'Pending';

                final color = statusColor(status);

                return Card(
                  color: Colors.white,
                  margin: const EdgeInsets.only(bottom: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Request ID',
                          style: TextStyle(color: Colors.black54),
                        ),
                        SelectableText(
                          request.id,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const Divider(height: 24),
                        Text(
                          name,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _serviceDetail('Phone', phone),
                        _serviceDetail('Purifier Model', model),
                        _serviceDetail('Service Issue', issue),
                        _serviceDetail('Preferred Date', date),
                        const Divider(height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Service Status',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            _statusBadge(status, color),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }

  static Widget _serviceDetail(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 125,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
