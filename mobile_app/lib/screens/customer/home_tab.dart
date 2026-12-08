import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/colors.dart';
import '../../core/config.dart';
import '../../core/localization.dart';
import '../../services/product_service.dart';
import '../../services/customer_state.dart';
import '../../services/platform_state.dart';
import '../../services/translation_service.dart';
import '../../services/tts_helper.dart';
import '../common/persona_chat_screen.dart';
import 'products/product_details_screen.dart';
import 'bulk_order_screen.dart';
import 'recurring_order_screen.dart';
import 'qa_tracking_screen.dart';
import 'fair_pricing_screen.dart';
import '../../services/recommendation_service.dart';
import '../../widgets/voice_input_field.dart';

class HomeTab extends StatefulWidget {
  final VoidCallback? onNavigateToCart;
  const HomeTab({super.key, this.onNavigateToCart});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  final CustomerState _customerState = CustomerState();
  String customerType = "Individual Customer";
  String searchQuery = "";
  String selectedCategory = "All"; // Active category filter
  String _sortBy = "default"; // default | price_asc | price_desc | rating_desc
  double? _maxPrice;
  double _minRating = 0.0;
  bool _inStockOnly = false;
  bool _organicOnly = false;
  double? _desiredQuantity;
  String _filterCrop = "";
  List<Map<String, dynamic>> _quantityFulfillmentRecs = [];
  bool _isLoadingFulfillment = false;
  final TextEditingController _searchController = TextEditingController();
  final ProductService _productService = ProductService();
  final RecommendationService _recService = RecommendationService();

  late String _activeCustomerId;
  int _lastOrderCount = 0;
  List<Map<String, dynamic>> _buyAgainRecs = [];
  List<Map<String, dynamic>> _pickedForYouRecs = [];
  List<Map<String, dynamic>> _youMayAlsoWantRecs = [];
  bool _isLoadingRecs = true;

  List<Map<String, dynamic>> _allProducts = [];
  bool _isLoadingProducts = true;

  // Category definitions with real produce images
  final List<Map<String, String>> _categories = [
    {
      'title': 'All',
      'imageUrl': 'https://images.unsplash.com/photo-1540420773420-3366772f4999?w=500&auto=format&fit=crop&q=80'
    },
    {
      'title': 'Vegetables',
      'imageUrl': 'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?w=500&auto=format&fit=crop&q=80'
    },
    {
      'title': 'Fruits',
      'imageUrl': 'https://images.unsplash.com/photo-1560806887-1e4cd0b6cbd6?w=500&auto=format&fit=crop&q=80'
    },
    {
      'title': 'Grains',
      'imageUrl': 'https://images.unsplash.com/photo-1586201375761-83865001e31c?w=500&auto=format&fit=crop&q=80'
    },
    {
      'title': 'Pulses',
      'imageUrl': 'https://images.unsplash.com/photo-1546069901-ba9599a7e63c?w=500&auto=format&fit=crop&q=80'
    },
  ];

  static const Map<String, String> _cropImages = {
    "Tomato": "https://images.unsplash.com/photo-1592924357228-91a4daadcfea?w=600&auto=format&fit=crop&q=80",
    "Potato": "https://images.unsplash.com/photo-1518977676601-b53f82aba655?w=600&auto=format&fit=crop&q=80",
    "Onion": "https://images.unsplash.com/photo-1618512496248-a07fe83aa8cb?w=600&auto=format&fit=crop&q=80",
    "Carrot": "https://images.unsplash.com/photo-1598170845058-12f6a67a9657?w=600&auto=format&fit=crop&q=80",
    "Cabbage": "https://images.unsplash.com/photo-1594282486552-05b4d80fbb9f?w=600&auto=format&fit=crop&q=80",
    "Green Peas": "https://thumb.wikimedia.org/wikipedia/commons/thumb/b/bc/Doperwt_rijserwt_peulen_Pisum_sativum.jpg/330px-Doperwt_rijserwt_peulen_Pisum_sativum.jpg",
    "Green Capsicum": "https://images.unsplash.com/photo-1563565375-f3fdfdbefa83?w=600&auto=format&fit=crop&q=80",
    "Green Chilli": "https://thumb.wikimedia.org/wikipedia/commons/thumb/1/15/Serranochilis.jpg/330px-Serranochilis.jpg",
    "Palak": "https://images.unsplash.com/photo-1576045057995-568f588f82fb?w=600&auto=format&fit=crop&q=80",
    "Coriander": "https://images.unsplash.com/photo-1608797178974-15b35a6018b3?w=600&auto=format&fit=crop&q=80",
    "Mint": "https://images.unsplash.com/photo-1628556270448-4d4e4148e1b1?w=600&auto=format&fit=crop&q=80",
    "Ginger": "https://thumb.wikimedia.org/wikipedia/commons/thumb/a/ad/Fresh_Ginger_Root.jpg/500px-Fresh_Ginger_Root.jpg",
    "Garlic": "https://images.unsplash.com/photo-1540148426945-6cf22a6b2383?w=600&auto=format&fit=crop&q=80",
    "Banana": "https://images.unsplash.com/photo-1571771894821-ce9b6c11b08e?w=600&auto=format&fit=crop&q=80",
    "Papaya": "https://images.unsplash.com/photo-1526318897912-3283331804f1?w=600&auto=format&fit=crop&q=80",
    "Pomegranate": "https://images.unsplash.com/photo-1553530666-ba11a7da3888?w=600&auto=format&fit=crop&q=80",
    "Grapes": "https://images.unsplash.com/photo-1537640538966-79f369143f8f?w=600&auto=format&fit=crop&q=80",
    "Ragi": "https://thumb.wikimedia.org/wikipedia/commons/thumb/6/6c/Finger_millet_3_11-21-02.jpg/330px-Finger_millet_3_11-21-02.jpg",
    "Rice": "https://images.unsplash.com/photo-1586201375761-83865001e31c?w=600&auto=format&fit=crop&q=80",
    "Apple": "https://images.unsplash.com/photo-1560806887-1e4cd0b6cbd6?w=600&auto=format&fit=crop&q=80",
    "Honey": "https://images.unsplash.com/photo-1558642452-9d2a7deb7f62?w=600&auto=format&fit=crop&q=80",
    "Wheat": "https://images.unsplash.com/photo-1574323347407-f5e1ad6d020b?w=600&auto=format&fit=crop&q=80"
  };

  static const Map<String, String> _categoryImages = {
    'Vegetables': 'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?w=500&auto=format&fit=crop&q=80',
    'Fruits': 'https://images.unsplash.com/photo-1560806887-1e4cd0b6cbd6?w=500&auto=format&fit=crop&q=80',
    'Grains': 'https://images.unsplash.com/photo-1586201375761-83865001e31c?w=500&auto=format&fit=crop&q=80',
    'Pulses': 'https://images.unsplash.com/photo-1546069901-ba9599a7e63c?w=500&auto=format&fit=crop&q=80',
    'default': 'https://images.unsplash.com/photo-1598170845058-12f6a67a9657?w=500&auto=format&fit=crop&q=80',
  };

  static String _resolveProduceImage(String? cropName, String? defaultUrl) {
    if (cropName != null && _cropImages.containsKey(cropName)) {
      return _cropImages[cropName]!;
    }
    // Check partial match
    if (cropName != null) {
      for (final entry in _cropImages.entries) {
        if (cropName.toLowerCase().contains(entry.key.toLowerCase())) {
          return entry.value;
        }
      }
    }
    return defaultUrl ?? _cropImages['Tomato']!;
  }

  @override
  void initState() {
    super.initState();
    final role = _customerState.role;
    if (role.contains("Hostel") || role.contains("PG")) {
      customerType = "Hostel / PG";
    } else if (role.contains("Hospital")) {
      customerType = "Hospital";
    } else {
      customerType = "Individual Customer";
    }
    _activeCustomerId = _customerState.customerId;
    _lastOrderCount = _customerState.orders.length;
    _customerState.addListener(_onCustomerStateChange);
    _loadProducts();
    _loadRecommendations();
  }

  Future<void> _loadRecommendations() async {
    setState(() => _isLoadingRecs = true);
    final activeCartCrops = _customerState.cart.keys.map((k) => k.split(' ').first).toList();
    final data = await _recService.getCustomerHomeDashboard(_activeCustomerId, cartCrops: activeCartCrops);
    if (data != null && data['sections'] != null) {
      if (mounted) {
        setState(() {
          _buyAgainRecs = List<Map<String, dynamic>>.from(data['sections']['buy_again']['items'] ?? []);
          _pickedForYouRecs = List<Map<String, dynamic>>.from(data['sections']['picked_for_you']['items'] ?? []);
          _youMayAlsoWantRecs = List<Map<String, dynamic>>.from(data['sections']['you_may_also_want']['items'] ?? []);
          _isLoadingRecs = false;
        });
      }
    } else {
      if (mounted) setState(() => _isLoadingRecs = false);
    }
  }

  @override
  void dispose() {
    _customerState.removeListener(_onCustomerStateChange);
    _searchController.dispose();
    super.dispose();
  }

  void _onCustomerStateChange() {
    if (mounted) {
      final role = _customerState.role;
      if (role.contains("Hostel") || role.contains("PG")) {
        customerType = "Hostel / PG";
      } else if (role.contains("Hospital")) {
        customerType = "Hospital";
      } else {
        customerType = "Individual Customer";
      }
      _activeCustomerId = _customerState.customerId;
      setState(() {});
      if (_customerState.orders.length != _lastOrderCount) {
        _lastOrderCount = _customerState.orders.length;
        _loadRecommendations();
      } else {
        _loadRecommendations();
      }
    }
  }

  Future<void> _loadProducts() async {
    setState(() {
      _isLoadingProducts = true;
    });
    try {
      final customList = PlatformState().customFarmerProducts.map((p) {
        final rawImg = (p['image_url'] ?? '').toString().trim();
        return {
          'name': p['name'] ?? 'Produce',
          'crop_name': p['crop_name'] ?? p['name'] ?? 'Produce',
          'price': p['price'] ?? '₹30/kg',
          'imageUrl': rawImg.isNotEmpty
              ? rawImg
              : _resolveProduceImage(p['name']?.toString(), null),
          'category': p['category'] ?? 'Vegetables',
          'rating': '5.0',
          'reviews': '1',
          'id': p['id']?.toString() ?? '',
          'farmer': p['farmer'] ?? p['farmer_name'] ?? 'Direct Producer',
          'in_stock': p['in_stock'] ?? true,
        };
      }).toList();

      final data = await _productService.getProducts(limit: 50);
      final List<dynamic> raw = data['products'] ?? [];
      final apiList = raw.map<Map<String, dynamic>>((p) {
        final category = (p['category'] ?? 'default').toString();
        final priceNum = (p['price'] ?? p['price_per_unit'] ?? 0);
        final unit = p['unit'] ?? 'kg';
        final qty = double.tryParse((p['stock_quantity'] ?? p['available_quantity'] ?? 100).toString()) ?? 0.0;
        final bool inStock = p['in_stock'] ?? (qty > 0 && p['status'] != 'OUT_OF_STOCK');
        final singleImg = (p['image_url'] ?? '').toString().trim();
        final listImg = (p['image_urls'] != null && (p['image_urls'] as List).isNotEmpty)
            ? p['image_urls'][0].toString().trim()
            : '';
        final rawImg = singleImg.isNotEmpty ? singleImg : listImg;
        final resolvedImg = _resolveProduceImage(
          p['name'] ?? p['crop_name'],
          rawImg.isNotEmpty ? rawImg : (_categoryImages[category] ?? _categoryImages['default']!),
        );
        return {
          'name': p['name'] ?? p['title'] ?? '',
          'crop_name': p['crop_name'] ?? p['name'] ?? '',
          'price': '₹${priceNum.toString()}/$unit',
          'imageUrl': resolvedImg,
          'category': category,
          'rating': (p['rating'] ?? 4.8).toString(),
          'reviews': (p['reviews'] ?? 42).toString(),
          'id': p['id']?.toString() ?? '',
          'farmer': p['farmer_name'] ?? 'Ramesh Kumar',
          'in_stock': inStock,
        };
      }).toList();

      final seen = <String>{};
      final merged = <Map<String, dynamic>>[];
      for (final item in [...customList, ...apiList]) {
        final key = '${item['name'].toString().trim().toLowerCase()}|${item['farmer'].toString().trim().toLowerCase()}';
        if (seen.add(key)) {
          merged.add(item);
        }
      }

      setState(() {
        _allProducts = merged;
        _isLoadingProducts = false;
      });
    } catch (e) {
      final customList = PlatformState().customFarmerProducts.map((p) => {
        'name': p['name'] ?? 'Produce',
        'price': p['price'] ?? '₹30/kg',
        'imageUrl': p['image_url'] ?? _resolveProduceImage(p['name']?.toString(), null),
        'category': p['category'] ?? 'Vegetables',
        'rating': '5.0',
        'reviews': '1',
        'id': p['id']?.toString() ?? '',
        'farmer': p['farmer'] ?? p['farmer_name'] ?? 'Direct Producer',
      }).toList();
      setState(() {
        _allProducts = customList;
        _isLoadingProducts = false;
      });
    }
  }

  Future<void> _translateVisibleProducts(String targetLang) async {
    if (targetLang == 'en') {
      await _loadProducts();
      return;
    }
    final svc = TranslationService();
    final updated = <Map<String, dynamic>>[];
    for (final prod in _allProducts) {
      final origName = (prod['original_name'] ?? prod['name'] ?? '').toString();
      final translatedName = await svc.translateText(origName, targetLanguage: targetLang);
      updated.add({
        ...prod,
        'original_name': origName,
        'name': translatedName,
      });
    }
    if (mounted) {
      setState(() {
        _allProducts = updated;
      });
    }
  }

  void _updateCartItem(Map<String, dynamic> item, int delta) {
    final name = item['name'].toString();
    final priceStr = item['price'].toString();
    final rawImg = (item['imageUrl'] ?? '').toString();
    final imageUrl = _resolveProduceImage(name, rawImg.isNotEmpty ? rawImg : null);
    final farmer = (item['farmer'] ?? 'Ramesh Kumar').toString();

    final priceMatch = RegExp(r'[\d\.]+').firstMatch(priceStr);
    final priceNum = priceMatch != null ? (double.tryParse(priceMatch.group(0)!) ?? 30.0) : 30.0;

    _customerState.updateQuantity(name, priceNum, priceStr, imageUrl, farmer, delta);

    if (delta > 0) {
      _recService.recordInteraction(_activeCustomerId, name, "CART");
      try {
        if (_activeCustomerId.length == 36) {
          Supabase.instance.client.from('user_interactions').insert({
            'buyer_id': _activeCustomerId,
            'interaction_type': 'ADD_TO_CART',
          }).catchError((_) {});
        }
      } catch (_) {}
    }
    _loadRecommendations();

    final newQty = _customerState.getQuantity(name);
    final message = newQty > 0
        ? "Updated cart: $newQty kg of $name"
        : "Removed $name from cart";

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
        backgroundColor: AppColors.lightGreenPrimary,
        action: SnackBarAction(
          label: "VIEW CART",
          textColor: Colors.white,
          onPressed: () {
            widget.onNavigateToCart?.call();
          },
        ),
      ),
    );
  }

  void _navigateToDetails(Map<String, dynamic> product) {
    final name = product['name']?.toString() ?? 'Produce';
    final img = _resolveProduceImage(name, product['imageUrl']);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerProductDetailsScreen(
          productName: name,
          price: product['price'],
          imageUrl: img,
          category: product['category'],
          farmerName: product['farmer'],
          rating: product['rating'],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Filter products based on active Search Query, Category, and Manual Filters
    final q = searchQuery.trim().toLowerCase();
    final fc = _filterCrop.trim().toLowerCase();
    final filteredProducts = _allProducts.where((product) {
      final name = product['name'].toString().toLowerCase();
      final cropName = (product['crop_name'] ?? '').toString().toLowerCase();
      final farmer = (product['farmer'] ?? '').toString().toLowerCase();
      final matchesSearch = q.isEmpty ||
          name.contains(q) ||
          cropName.contains(q) ||
          farmer.contains(q);
      final matchesCropFilter = fc.isEmpty ||
          name.contains(fc) ||
          cropName.contains(fc);
      final matchesCategory = selectedCategory == "All" ||
          product['category'].toString().toLowerCase() == selectedCategory.toLowerCase();
      final priceVal = _parsePrice(product['price']);
      final matchesPrice = _maxPrice == null || priceVal <= _maxPrice!;
      final ratingVal = double.tryParse((product['rating'] ?? '0').toString()) ?? 0.0;
      final matchesRating = ratingVal >= _minRating;
      final inStock = product['in_stock'] ?? true;
      final matchesStock = !_inStockOnly || inStock == true;
      final matchesOrganic = !_organicOnly || name.contains('organic');
      return matchesSearch &&
          matchesCropFilter &&
          matchesCategory &&
          matchesPrice &&
          matchesRating &&
          matchesStock &&
          matchesOrganic;
    }).toList();

    if (_sortBy == 'price_asc') {
      filteredProducts.sort((a, b) => _parsePrice(a['price']).compareTo(_parsePrice(b['price'])));
    } else if (_sortBy == 'price_desc') {
      filteredProducts.sort((a, b) => _parsePrice(b['price']).compareTo(_parsePrice(a['price'])));
    } else if (_sortBy == 'rating_desc') {
      filteredProducts.sort((a, b) {
        final rA = double.tryParse((a['rating'] ?? '0').toString()) ?? 0.0;
        final rB = double.tryParse((b['rating'] ?? '0').toString()) ?? 0.0;
        return rB.compareTo(rA);
      });
    }

    final totalCartCount = _customerState.cartCount;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "👋 Welcome ${_customerState.name.split(' ').first}",
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: AppColors.text,
                      ),
                    ),
                    Text(
                      "${_customerState.role} • ${_customerState.location}",
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.forum_outlined, color: AppColors.lightGreenPrimary),
                      tooltip: 'Chat with Delivery Partner',
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PersonaChatScreen(
                              currentPersona: 'CUSTOMER',
                              currentUserName: _customerState.name,
                            ),
                          ),
                        );
                      },
                    ),
                    PersonaLanguageSelector(
                      persona: 'CUSTOMER',
                      onChanged: (langCode) => _translateVisibleProducts(langCode),
                    ),
                    const SizedBox(width: 4),
                    Stack(
                      children: [
                        CircleAvatar(
                          backgroundColor: AppColors.mintLight,
                          child: const Icon(Icons.shopping_basket_outlined, color: AppColors.lightGreenPrimary),
                        ),
                        if (totalCartCount > 0)
                          Positioned(
                            right: 0,
                            top: 0,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                color: AppColors.accentOrange,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                "$totalCartCount",
                                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Mode Selector
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.creamSurface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.creamBorder),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: customerType,
                  isExpanded: true,
                  icon: const Icon(Icons.arrow_drop_down, color: AppColors.lightGreenPrimary),
                  items: const [
                    DropdownMenuItem(
                      value: "Individual Customer",
                      child: Text("Individual Customer Mode", style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.text)),
                    ),
                    DropdownMenuItem(
                      value: "Hostel / PG",
                      child: Text("Hostel & PG Customer Mode", style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.text)),
                    ),
                    DropdownMenuItem(
                      value: "Hospital",
                      child: Text("Hospital Customer Mode", style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.text)),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        customerType = val;
                      });
                    }
                  },
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Search Bar + Manual Filter Button
            Row(
              children: [
                Expanded(
                  child: VoiceInputField(
                    controller: _searchController,
                    hintText: "Search organic produce & crops...",
                    prefixIcon: Icons.search,
                    onChanged: (val) {
                      setState(() {
                        searchQuery = val;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 10),
                InkWell(
                  onTap: _showFilterSheet,
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    height: 52,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: _hasActiveFilters ? AppColors.lightGreenPrimary : AppColors.creamSurface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _hasActiveFilters ? AppColors.lightGreenPrimary : AppColors.creamBorder,
                      ),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.tune_rounded,
                              color: _hasActiveFilters ? Colors.white : AppColors.lightGreenPrimary,
                              size: 22,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              "Filter",
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: _hasActiveFilters ? Colors.white : AppColors.text,
                              ),
                            ),
                          ],
                        ),
                        if (_activeFilterCount > 0)
                          Positioned(
                            right: -8,
                            top: -6,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                color: AppColors.accentOrange,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                "$_activeFilterCount",
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),

            // Customer Mode Conditional View
            if (customerType == "Individual Customer") ...[
              _buildIndividualCustomerView(filteredProducts),
            ] else if (customerType == "Hostel / PG") ...[
              _buildHostelPgView(),
            ] else ...[
              _buildHospitalView(),
            ],
          ],
        ),
      ),
    );
  }

  bool get _hasActiveFilters =>
      selectedCategory != "All" ||
      _sortBy != "default" ||
      _maxPrice != null ||
      _minRating > 0.0 ||
      _inStockOnly ||
      _organicOnly ||
      _filterCrop.trim().isNotEmpty ||
      (_desiredQuantity != null && _desiredQuantity! > 0);

  int get _activeFilterCount {
    int count = 0;
    if (selectedCategory != "All") count++;
    if (_sortBy != "default") count++;
    if (_maxPrice != null) count++;
    if (_minRating > 0.0) count++;
    if (_inStockOnly) count++;
    if (_organicOnly) count++;
    if (_filterCrop.trim().isNotEmpty) count++;
    if (_desiredQuantity != null && _desiredQuantity! > 0) count++;
    return count;
  }

  double _parsePrice(dynamic priceValue) {
    final raw = (priceValue ?? '0').toString();
    final match = RegExp(r'[\d.]+').firstMatch(raw);
    return double.tryParse(match?.group(0) ?? '0') ?? 0.0;
  }

  void _resetFilters() {
    setState(() {
      selectedCategory = "All";
      _sortBy = "default";
      _maxPrice = null;
      _minRating = 0.0;
      _inStockOnly = false;
      _organicOnly = false;
      _filterCrop = "";
      _desiredQuantity = null;
      _quantityFulfillmentRecs = [];
    });
  }

  Future<void> _loadQuantityFulfillment() async {
    final qty = _desiredQuantity;
    if (qty == null || qty <= 0) {
      setState(() => _quantityFulfillmentRecs = []);
      return;
    }
    setState(() => _isLoadingFulfillment = true);
    try {
      final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 6)));
      final cropFilter = _filterCrop.trim().isNotEmpty
          ? _filterCrop.trim()
          : searchQuery.trim();
      final res = await dio.post(
        '${AppConfig.baseUrl}/recommendations/fulfill-quantity',
        data: {
          if (cropFilter.isNotEmpty) 'crop_name': cropFilter,
          'required_quantity': qty,
          if (_maxPrice != null) 'max_price_per_kg': _maxPrice,
        },
      );
      if (res.statusCode == 200 && res.data is Map && mounted) {
        final rawList = res.data['recommendations'] as List<dynamic>? ?? [];
        setState(() {
          _quantityFulfillmentRecs = rawList.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _isLoadingFulfillment = false;
        });
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoadingFulfillment = false);
  }

  void _showFilterSheet() {
    String tempCategory = selectedCategory;
    String tempSortBy = _sortBy;
    double? tempMaxPrice = _maxPrice;
    double tempMinRating = _minRating;
    bool tempInStockOnly = _inStockOnly;
    bool tempOrganicOnly = _organicOnly;
    String tempFilterCrop = _filterCrop;
    final cropController = TextEditingController(text: tempFilterCrop);
    double? tempDesiredQty = _desiredQuantity;
    final qtyController = TextEditingController(
      text: tempDesiredQty != null ? tempDesiredQty.toStringAsFixed(0) : '',
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "Filter & Sort Produce",
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text),
                        ),
                        TextButton(
                          onPressed: () {
                            setModalState(() {
                              tempCategory = "All";
                              tempSortBy = "default";
                              tempMaxPrice = null;
                              tempMinRating = 0.0;
                              tempInStockOnly = false;
                              tempOrganicOnly = false;
                              tempFilterCrop = "";
                              cropController.clear();
                              tempDesiredQty = null;
                              qtyController.clear();
                            });
                          },
                          child: const Text("Reset", style: TextStyle(color: AppColors.accentOrange)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text("Particular Crop (Optional)", style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.text)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: cropController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        hintText: "e.g. Tomato, Onion, Ragi",
                        prefixIcon: Icon(Icons.eco_outlined, size: 18),
                        isDense: true,
                      ),
                      onChanged: (val) {
                        setModalState(() {
                          tempFilterCrop = val;
                        });
                      },
                    ),
                    const SizedBox(height: 14),
                    const Text("Category", style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.text)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _categories.map((cat) {
                        final title = cat['title']!;
                        final selected = tempCategory.toLowerCase() == title.toLowerCase();
                        return ChoiceChip(
                          label: Text(title),
                          selected: selected,
                          selectedColor: AppColors.mintLight,
                          labelStyle: TextStyle(
                            color: selected ? AppColors.lightGreenPrimary : AppColors.text,
                            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                          ),
                          onSelected: (_) => setModalState(() => tempCategory = title),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    const Text("Sort By", style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.text)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ('default', 'Default'),
                        ('price_asc', 'Price: Low to High'),
                        ('price_desc', 'Price: High to Low'),
                        ('rating_desc', 'Top Rated'),
                      ].map((opt) {
                        final selected = tempSortBy == opt.$1;
                        return ChoiceChip(
                          label: Text(opt.$2),
                          selected: selected,
                          selectedColor: AppColors.mintLight,
                          labelStyle: TextStyle(
                            color: selected ? AppColors.lightGreenPrimary : AppColors.text,
                            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                          ),
                          onSelected: (_) => setModalState(() => tempSortBy = opt.$1),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("Max Price (₹/kg)", style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.text)),
                        Text(
                          tempMaxPrice == null ? "Any" : "Up to ₹${tempMaxPrice!.round()}/kg",
                          style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.lightGreenPrimary),
                        ),
                      ],
                    ),
                    Slider(
                      value: tempMaxPrice ?? 500.0,
                      min: 10.0,
                      max: 500.0,
                      divisions: 49,
                      activeColor: AppColors.lightGreenPrimary,
                      onChanged: (val) {
                        setModalState(() {
                          tempMaxPrice = val >= 500.0 ? null : val;
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    const Text("Minimum Rating", style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.text)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        (0.0, 'Any'),
                        (4.0, '4.0+ ★'),
                        (4.5, '4.5+ ★'),
                      ].map((opt) {
                        final selected = tempMinRating == opt.$1;
                        return ChoiceChip(
                          label: Text(opt.$2),
                          selected: selected,
                          selectedColor: AppColors.mintLight,
                          labelStyle: TextStyle(
                            color: selected ? AppColors.lightGreenPrimary : AppColors.text,
                            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                          ),
                          onSelected: (_) => setModalState(() => tempMinRating = opt.$1),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    const Text("Required Quantity (kg)", style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.text)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [null, 5.0, 10.0, 20.0, 50.0].map((qOpt) {
                        final selected = tempDesiredQty == qOpt;
                        return ChoiceChip(
                          label: Text(qOpt == null ? 'Any' : '${qOpt.toInt()} kg'),
                          selected: selected,
                          selectedColor: AppColors.mintLight,
                          onSelected: (_) {
                            setModalState(() {
                              tempDesiredQty = qOpt;
                              qtyController.text = qOpt != null ? qOpt.toInt().toString() : '';
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: qtyController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        hintText: "Or enter custom kg (e.g. 20) for multi-farmer split",
                        prefixIcon: Icon(Icons.scale, size: 18),
                        isDense: true,
                      ),
                      onChanged: (val) {
                        setModalState(() {
                          tempDesiredQty = double.tryParse(val.trim());
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text("In Stock Only", style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                      value: tempInStockOnly,
                      activeThumbColor: AppColors.lightGreenPrimary,
                      onChanged: (val) => setModalState(() => tempInStockOnly = val),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text("Organic Produce Only", style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                      value: tempOrganicOnly,
                      activeThumbColor: AppColors.lightGreenPrimary,
                      onChanged: (val) => setModalState(() => tempOrganicOnly = val),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.lightGreenPrimary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () {
                          setState(() {
                            selectedCategory = tempCategory;
                            _sortBy = tempSortBy;
                            _maxPrice = tempMaxPrice;
                            _minRating = tempMinRating;
                            _inStockOnly = tempInStockOnly;
                            _organicOnly = tempOrganicOnly;
                            _filterCrop = tempFilterCrop.trim();
                            _desiredQuantity = tempDesiredQty;
                          });
                          Navigator.pop(ctx);
                          _loadQuantityFulfillment();
                        },
                        child: const Text("Apply Filters", style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildProduceListSection(List<Map<String, dynamic>> products) {
    final bool isSearchingOrFiltering = searchQuery.trim().isNotEmpty || _hasActiveFilters;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                searchQuery.trim().isNotEmpty
                    ? "Search Results (${products.length})"
                    : (selectedCategory != "All"
                        ? "$selectedCategory Produce (${products.length})"
                        : (_hasActiveFilters ? "Filtered Produce (${products.length})" : "Fresh Farm Produce")),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text),
              ),
            ),
            if (isSearchingOrFiltering && _hasActiveFilters)
              TextButton(
                onPressed: _resetFilters,
                child: const Text("Clear Filters", style: TextStyle(fontSize: 12, color: AppColors.accentOrange)),
              ),
            TextButton.icon(
              onPressed: () {
                _loadProducts();
                _loadRecommendations();
              },
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text("Refresh", style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_isLoadingProducts)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 30),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (products.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: Column(
                children: [
                  const Icon(Icons.search_off, size: 48, color: Colors.grey),
                  const SizedBox(height: 8),
                  Text(
                    "No produce found for category \"$selectedCategory\"${searchQuery.isNotEmpty ? ' matching "$searchQuery"' : ''}",
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.grey),
                  ),
                  if (_hasActiveFilters) ...[
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: _resetFilters,
                      child: const Text("Reset Filters"),
                    ),
                  ],
                ],
              ),
            ),
          )
        else
          Column(
            children: products.map((prod) {
              final qty = _customerState.getQuantity(prod['name']);
              return ProductCard(
                productName: prod['name'],
                price: prod['price'],
                imageUrl: prod['imageUrl'] ?? '',
                rating: prod['rating'],
                reviews: prod['reviews'],
                farmerName: prod['farmer'] ?? 'Ramesh Kumar',
                inStock: prod['in_stock'] ?? true,
                quantityInCart: qty,
                onTap: () => _navigateToDetails(prod),
                onAdd: () => _updateCartItem(prod, 1),
                onMinus: () => _updateCartItem(prod, -1),
              );
            }).toList(),
          ),
      ],
    );
  }

  Widget _buildQuantityFulfillmentSection() {
    if (_desiredQuantity == null || _desiredQuantity! <= 0) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Smart Fulfillment for ${_desiredQuantity!.toStringAsFixed(0)} kg",
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.lightGreenPrimary),
        ),
        const SizedBox(height: 4),
        const Text(
          "Cost-optimal single-farmer & multi-farmer split combinations based on live availability:",
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 10),
        if (_isLoadingFulfillment)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_quantityFulfillmentRecs.isEmpty)
          const Text("No matching farmer combinations found for this quantity.", style: TextStyle(color: Colors.grey))
        else
          ..._quantityFulfillmentRecs.map((cropRec) {
            final cropName = cropRec['crop_name']?.toString() ?? 'Produce';
            final options = (cropRec['options'] as List<dynamic>? ?? [])
                .map((o) => Map<String, dynamic>.from(o as Map))
                .toList();
            return Card(
              margin: const EdgeInsets.only(bottom: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              color: Colors.white,
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "$cropName • Target ${_desiredQuantity!.toStringAsFixed(0)} kg",
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.text),
                    ),
                    const SizedBox(height: 10),
                    ...options.map((opt) {
                      final farmers = (opt['farmers'] as List<dynamic>? ?? [])
                          .map((f) => Map<String, dynamic>.from(f as Map))
                          .toList();
                      final isBest = opt['is_best_price'] == true;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isBest ? const Color(0xFFE8F5E9) : AppColors.creamSurface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isBest ? AppColors.lightGreenPrimary : AppColors.creamBorder,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    opt['label']?.toString() ?? 'Fulfillment Option',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                  ),
                                ),
                                if (isBest)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: AppColors.lightGreenPrimary,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Text("BEST PRICE", style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ...farmers.map((f) => Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 2),
                                  child: Text(
                                    "• ${f['take_quantity']} ${f['unit']} from ${f['farmer_name']} @ ₹${f['price_per_unit']}/${f['unit']} = ₹${f['subtotal']} (Avail: ${f['available_quantity']} ${f['unit']})",
                                    style: const TextStyle(fontSize: 12, color: Colors.black87),
                                  ),
                                )),
                            const SizedBox(height: 8),
                            Text(
                              "Total: ${opt['total_quantity']} kg • ₹${opt['total_cost']} (Avg ₹${opt['avg_price_per_kg']}/kg)",
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: Color(0xFF1B5E20)),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                icon: const Icon(Icons.add_shopping_cart, size: 16),
                                label: Text(
                                  farmers.length > 1
                                      ? "Add ${farmers.length}-Farmer Split to Cart"
                                      : "Add ${opt['total_quantity']} kg to Cart",
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.lightGreenPrimary,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: () {
                                  for (final f in farmers) {
                                    final take = ((f['take_quantity'] as num?)?.toDouble() ?? 1.0).round();
                                    final fCrop = (f['crop_name'] ?? cropName).toString();
                                    final fFarmer = (f['farmer_name'] ?? 'Direct Farmer').toString();
                                    final pName = '${f['title'] ?? fCrop} ($fFarmer)';
                                    final img = _resolveProduceImage(
                                      fCrop,
                                      (f['image_url'] ?? '').toString(),
                                    );
                                    _customerState.updateQuantity(
                                      pName,
                                      (f['price_per_unit'] as num?)?.toDouble() ?? 30.0,
                                      "₹${f['price_per_unit']}/${f['unit'] ?? 'kg'}",
                                      img,
                                      fFarmer,
                                      take > 0 ? take : 1,
                                    );
                                  }
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text("Added ${opt['total_quantity']} kg ($cropName) to cart!"),
                                      backgroundColor: AppColors.lightGreenPrimary,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildIndividualCustomerView(List<Map<String, dynamic>> products) {
    final bool prioritizeResults = searchQuery.trim().isNotEmpty || _hasActiveFilters;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_desiredQuantity != null && _desiredQuantity! > 0) _buildQuantityFulfillmentSection(),
        if (prioritizeResults) ...[
          _buildProduceListSection(products),
          const SizedBox(height: 25),
        ],
        // ---------------------------------------------------------------------
        // ⚖️ SECTION: FAIR PRICING & 4-WAY PAYOUT ACCESS
        // ---------------------------------------------------------------------
        InkWell(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const FairPricingScreen()),
            );
          },
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1B5E20), Color(0xFF2E7D32)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.green.withValues(alpha: 0.2),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.scale, color: Colors.white, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text(
                        '⚖️ APMC Fair Pricing & 4-Way Split',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Farmer gets 68% direct payout (+268% boost)',
                        style: TextStyle(color: Color(0xFFE8F5E9), fontSize: 11),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 14),
              ],
            ),
          ),
        ),

        // ---------------------------------------------------------------------
        // 🥦 SECTION 1: INTERACTIVE CATEGORIES (Round Icons Click to Filter List)
        // ---------------------------------------------------------------------
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              "Categories",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text),
            ),
            if (selectedCategory != "All")
              TextButton(
                onPressed: () {
                  setState(() {
                    selectedCategory = "All";
                  });
                },
                child: const Text("Show All", style: TextStyle(fontSize: 12, color: AppColors.lightGreenPrimary)),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: _categories.map((cat) {
            final isSelected = selectedCategory.toLowerCase() == cat['title']!.toLowerCase();
            return GestureDetector(
              onTap: () {
                setState(() {
                  selectedCategory = cat['title']!;
                });
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      selectedCategory == "All"
                          ? "Showing all produce"
                          : "Filtered product list for ${cat['title']}",
                    ),
                    duration: const Duration(seconds: 1),
                    backgroundColor: AppColors.lightGreenPrimary,
                  ),
                );
              },
              child: Column(
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected ? AppColors.lightGreenPrimary : AppColors.creamSurface,
                      border: Border.all(
                        color: isSelected ? AppColors.lightGreenPrimary : AppColors.creamBorder,
                        width: isSelected ? 2.5 : 1.0,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: AppColors.lightGreenPrimary.withValues(alpha: 0.25),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              )
                            ]
                          : [],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(30),
                      child: Image.network(
                        cat['imageUrl']!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, ei, es) => Container(
                          color: AppColors.mintLight,
                          child: const Icon(Icons.eco, color: AppColors.lightGreenPrimary),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    cat['title']!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      color: isSelected ? AppColors.lightGreenPrimary : AppColors.text,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 25),

        // ---------------------------------------------------------------------
        // 🛒 SECTION 2: RECOMMENDATIONS (Buy Again, Recommended, Frequently Bought Together)
        // ---------------------------------------------------------------------

        // 1. Buy Again (only shown from real order history)
        if (_buyAgainRecs.isNotEmpty) ...[
          _buildMultiModelSection(
            title: "Buy Again",
            icon: Icons.replay_rounded,
            iconColor: AppColors.lightGreenPrimary,
            items: _buyAgainRecs,
          ),
          const SizedBox(height: 25),
        ],

        // 2. Recommended For You (Collaborative Filtering)
        if (_pickedForYouRecs.isNotEmpty) ...[
          _buildMultiModelSection(
            title: "Recommended For You",
            icon: Icons.favorite_border,
            iconColor: const Color(0xFFC62828),
            items: _pickedForYouRecs,
          ),
          const SizedBox(height: 25),
        ],

        // 3. Frequently Bought Together (FP-Growth Association Rules)
        if (_youMayAlsoWantRecs.isNotEmpty) ...[
          _buildMultiModelSection(
            title: "Frequently Bought Together",
            icon: Icons.shopping_bag_outlined,
            iconColor: AppColors.accentOrange,
            items: _youMayAlsoWantRecs,
          ),
          const SizedBox(height: 25),
        ],

        // ---------------------------------------------------------------------
        // 🌽 SECTION 3: ALL CROP LISTINGS (Shown at bottom when not searching/filtering)
        // ---------------------------------------------------------------------
        if (!prioritizeResults) _buildProduceListSection(products),
      ],
    );
  }

  Widget _buildHostelPgView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Hostel & PG Mess Procurement",
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        _buildActionCard(
          title: "Bulk Produce Orders",
          subtitle: "Order 50kg - 1000kg sacks with wholesale discounts.",
          icon: Icons.scale,
          color: AppColors.lightGreenPrimary,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BulkOrderScreen()),
            );
          },
        ),
        _buildActionCard(
          title: "Recurring Mess Subscriptions",
          subtitle: "Schedule automated weekly deliveries for tomatoes, onions & rice.",
          icon: Icons.loop,
          color: AppColors.accentOrange,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const RecurringOrderScreen()),
            );
          },
        ),
        const SizedBox(height: 20),
        _buildMultiModelSection(
          title: "Frequently Ordered for Mess",
          icon: Icons.replay_rounded,
          iconColor: AppColors.lightGreenPrimary,
          items: _buyAgainRecs.isNotEmpty ? _buyAgainRecs : _allProducts.take(4).toList(),
        ),
        const SizedBox(height: 20),
        _buildMultiModelSection(
          title: "Popular Mess Pairings",
          icon: Icons.shopping_bag_outlined,
          iconColor: AppColors.accentOrange,
          items: _youMayAlsoWantRecs.isNotEmpty ? _youMayAlsoWantRecs : _allProducts.skip(4).take(4).toList(),
        ),
      ],
    );
  }

  Widget _buildHospitalView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Hospital Dietary Procurement",
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        _buildActionCard(
          title: "Quality Inspection Reports",
          subtitle: "View lab-tested pesticide and organic residue certificates.",
          icon: Icons.verified,
          color: AppColors.lightGreenPrimary,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const QaTrackingScreen()),
            );
          },
        ),
        const SizedBox(height: 20),
        _buildMultiModelSection(
          title: "Frequently Ordered Dietary Items",
          icon: Icons.replay_rounded,
          iconColor: AppColors.lightGreenPrimary,
          items: _buyAgainRecs.isNotEmpty ? _buyAgainRecs : _allProducts.take(4).toList(),
        ),
        const SizedBox(height: 20),
        _buildMultiModelSection(
          title: "Recommended Nutrition Essentials",
          icon: Icons.favorite_border,
          iconColor: const Color(0xFFC62828),
          items: _pickedForYouRecs.isNotEmpty ? _pickedForYouRecs : _allProducts.skip(2).take(4).toList(),
        ),
      ],
    );
  }

  Widget _buildActionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.creamSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.creamBorder),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(12),
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          radius: 24,
          child: Icon(icon, color: color),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
        onTap: onTap,
      ),
    );
  }

  Widget _buildMultiModelSection({
    required String title,
    required IconData icon,
    required Color iconColor,
    required List<Map<String, dynamic>> items,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: iconColor, size: 20),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.text),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 240,
          child: _isLoadingRecs
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? const Center(child: Text("No items available", style: TextStyle(fontSize: 12, color: Colors.grey)))
                  : ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final name = item['crop_name'] ?? item['name'] ?? 'Fresh Produce';
                        final price = item['price_per_unit'] != null
                            ? '₹${item['price_per_unit']}/${item['unit'] ?? 'kg'}'
                            : (item['price']?.toString() ?? '₹35/kg');
                        final img = _resolveProduceImage(name, item['image_url'] ?? item['imageUrl']);
                        final farmer = item['farmer_name'] ?? item['farmer'] ?? 'Mandya Corridor Farmer';
                        final rating = (item['rating_avg'] ?? item['rating'] ?? 4.8).toString();
                        final qty = _customerState.getQuantity(name);

                        return RecommendationCard(
                          name: name,
                          price: price,
                          rating: '$rating ⭐',
                          imageUrl: img,
                          farmer: farmer,
                          quantityInCart: qty,
                          onTap: () => _navigateToDetails({
                            'name': name,
                            'price': price,
                            'imageUrl': img,
                            'farmer': farmer,
                            'rating': rating,
                            'category': item['category'] ?? 'Vegetables',
                          }),
                          onAdd: () => _updateCartItem({
                            'name': name,
                            'price': price,
                            'imageUrl': img,
                            'farmer': farmer,
                            'rating': rating,
                            'category': item['category'] ?? 'Vegetables',
                          }, 1),
                          onMinus: () => _updateCartItem({
                            'name': name,
                            'price': price,
                            'imageUrl': img,
                            'farmer': farmer,
                            'rating': rating,
                            'category': item['category'] ?? 'Vegetables',
                          }, -1),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// 🟢 RECOMMENDATION CARD WITH DIRECT - / + QUICK CART CONTROLS & CLEAN HEIGHT
// -----------------------------------------------------------------------------
class RecommendationCard extends StatelessWidget {
  final String name;
  final String price;
  final String rating;
  final String imageUrl;
  final String farmer;
  final int quantityInCart;
  final VoidCallback onTap;
  final VoidCallback onAdd;
  final VoidCallback onMinus;

  const RecommendationCard({
    super.key,
    required this.name,
    required this.price,
    required this.rating,
    required this.imageUrl,
    required this.farmer,
    required this.quantityInCart,
    required this.onTap,
    required this.onAdd,
    required this.onMinus,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 160,
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        color: AppColors.creamSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.creamBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Produce Image Stack (Clicking image or title opens full product description)
          GestureDetector(
            onTap: onTap,
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                  child: Image.network(
                    imageUrl,
                    height: 95,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, ei, es) => Container(
                      height: 95,
                      color: AppColors.mintLight,
                      child: const Icon(Icons.eco, color: AppColors.lightGreenPrimary),
                    ),
                  ),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      rating,
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.amber),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Name, Price & Quick Cart Controls
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Tapping name opens full description
                GestureDetector(
                  onTap: onTap,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.text),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        price,
                        style: const TextStyle(color: AppColors.lightGreenPrimary, fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // Direct [-] [ Qty ] [+] Quick Cart Buttons
                Row(
                  children: [
                    if (quantityInCart > 0) ...[
                      InkWell(
                        onTap: onMinus,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: AppColors.mintLight,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: AppColors.lightGreenAccent),
                          ),
                          child: const Icon(Icons.remove, size: 14, color: AppColors.lightGreenPrimary),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          "$quantityInCart",
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.lightGreenPrimary),
                        ),
                      ),
                    ],
                    Expanded(
                      child: InkWell(
                        onTap: onAdd,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          decoration: BoxDecoration(
                            color: AppColors.lightGreenPrimary,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: const [
                              Icon(Icons.add, size: 14, color: Colors.white),
                              SizedBox(width: 2),
                              Text("Add", style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 🟢 PRODUCT CARD WITH DIRECT - / + QUICK CART CONTROLS & FULL DESCRIPTION TAP
// -----------------------------------------------------------------------------
class ProductCard extends StatelessWidget {
  final String productName;
  final String price;
  final String imageUrl;
  final String rating;
  final String reviews;
  final String farmerName;
  final bool inStock;
  final int quantityInCart;
  final VoidCallback onTap;
  final VoidCallback onAdd;
  final VoidCallback onMinus;

  const ProductCard({
    super.key,
    required this.productName,
    required this.price,
    required this.imageUrl,
    required this.rating,
    required this.reviews,
    required this.farmerName,
    this.inStock = true,
    required this.quantityInCart,
    required this.onTap,
    required this.onAdd,
    required this.onMinus,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.creamSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.creamBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              // Product Image (Clicking opens details)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  imageUrl,
                  width: 64,
                  height: 64,
                  fit: BoxFit.cover,
                  errorBuilder: (_, ei, es) => Container(
                    width: 64,
                    height: 64,
                    color: AppColors.mintLight,
                    child: const Icon(Icons.eco, color: AppColors.lightGreenPrimary),
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // Title & Info (Clicking opens details)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      productName,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.text),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            "Farmer: $farmerName",
                            style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        InkWell(
                          onTap: () {
                            final lang = Provider.of<LanguageProvider>(context, listen: false).getPersonaLanguage('CUSTOMER');
                            TtsHelper.speak("$productName by Farmer $farmerName, $price", languageCode: lang);
                          },
                          borderRadius: BorderRadius.circular(10),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            child: Icon(Icons.volume_up_rounded, size: 15, color: AppColors.lightGreenPrimary),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          price,
                          style: const TextStyle(color: AppColors.lightGreenPrimary, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.star, color: Colors.amber, size: 14),
                        Text(
                          " $rating ($reviews)",
                          style: const TextStyle(color: Colors.grey, fontSize: 11),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: inStock ? Colors.green.shade50 : Colors.red.shade50,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            inStock ? "In Stock" : "Out of Stock",
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: inStock ? Colors.green.shade700 : Colors.red.shade700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Direct [-] [ Qty ] [+] Quick Cart Controls (disabled when Out of Stock)
              if (!inStock)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Text(
                    "Out of Stock",
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.red.shade700),
                  ),
                )
              else
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.mintLight,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.lightGreenAccent),
                  ),
                  child: Row(
                    children: [
                      if (quantityInCart > 0) ...[
                        IconButton(
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.remove, size: 16, color: AppColors.lightGreenPrimary),
                          onPressed: onMinus,
                        ),
                        Text(
                          "$quantityInCart",
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.lightGreenPrimary),
                        ),
                      ],
                      IconButton(
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.add, size: 16, color: AppColors.lightGreenPrimary),
                        onPressed: onAdd,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}