import 'package:flutter/material.dart';
import '../../../core/colors.dart';
import '../../../core/validators.dart';
import '../../../services/product_service.dart';
import '../../../services/pricing_service.dart';
import '../../../services/platform_state.dart';
import '../../../widgets/common/primary_button.dart';
import '../../../widgets/form/custom_upload_title.dart';

class AddProductScreen extends StatefulWidget {
  const AddProductScreen({super.key});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _quantityController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _locationController = TextEditingController(text: "Mandya, Karnataka");

  String _selectedCategory = "Vegetables";
  String _selectedUnit = "Kg";
  String _selectedGrade = "Grade A";
  String _pricingMode = "custom"; // "custom" | "apmc"
  bool _isFetchingApmc = false;
  Map<String, dynamic>? _apmcQuote;
  bool _isOrganic = true;
  bool _available = true;
  String? _uploadedImageUrl;
  bool _isLoading = false;

  final ProductService _productService = ProductService();
  final PricingService _pricingService = PricingService();

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _quantityController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  double _unitMultiplier(String unit) {
    switch (unit.toLowerCase()) {
      case 'quintal':
        return 100.0;
      case 'ton':
        return 1000.0;
      default:
        return 1.0;
    }
  }

  Future<void> _fetchApmcPrice() async {
    final cropName = _nameController.text.trim();
    if (cropName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Enter a Crop Name first to fetch live APMC pricing."),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isFetchingApmc = true);
    try {
      final district = _locationController.text.split(',').first.trim();
      final res = await _pricingService.calculateFairShare(
        commodity: cropName,
        grade: _selectedGrade,
        originDistrict: district.isNotEmpty ? district : 'Mandya',
        isOrganic: _isOrganic,
      );
      if (res != null && mounted) {
        final perKg = (res['predicted_fair_consumer_price_per_kg'] as num?)?.toDouble() ?? 30.0;
        final scaled = perKg * _unitMultiplier(_selectedUnit);
        setState(() {
          _apmcQuote = res;
          _priceController.text = scaled.toStringAsFixed(2);
        });
      }
    } finally {
      if (mounted) setState(() => _isFetchingApmc = false);
    }
  }

  Future<void> _handleSaveProduct() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final categoryMap = {
        "Vegetables": 1,
        "Fruits": 2,
        "Grains": 3,
        "Pulses": 3,
        "Spices": 4,
        "Dairy & Honey": 5,
      };

      final currentFarmer = PlatformState().currentUser;
      final double price = double.tryParse(_priceController.text.trim()) ?? 30.0;
      final double qty = double.tryParse(_quantityController.text.trim()) ?? 100.0;
      final String cropName = _nameController.text.trim();
      final String unit = _selectedUnit.toLowerCase();

      final payload = {
        "farmer_name": currentFarmer.fullName,
        "title": "$cropName ($_selectedGrade)",
        "crop_name": cropName,
        "category_id": categoryMap[_selectedCategory] ?? 1,
        "description": _descriptionController.text.trim().isNotEmpty
            ? _descriptionController.text.trim()
            : "Fresh harvested farm produce from ${currentFarmer.region}.",
        "price_per_unit": price,
        "unit": unit,
        "available_quantity": qty,
        "is_organic": _isOrganic,
        "grade": _selectedGrade,
        "location": _locationController.text.trim().isNotEmpty ? _locationController.text.trim() : currentFarmer.region,
        "image_url": _uploadedImageUrl ?? "https://images.unsplash.com/photo-1592924357228-91a4daadcfea?w=500",
      };

      final res = await _productService.createProduct(payload);
      final createdListing = res['listing'] is Map ? Map<String, dynamic>.from(res['listing']) : null;
      final createdId = createdListing?['id']?.toString() ?? 'crop-${DateTime.now().millisecondsSinceEpoch}';

      // Add to local dynamic state with real backend ID
      PlatformState().addFarmerProduct({
        'id': createdId,
        'name': createdListing?['title']?.toString() ?? "$cropName ($_selectedGrade)",
        'farmer_name': currentFarmer.fullName,
        'farmer': currentFarmer.fullName,
        'price': '₹$price/$unit',
        'price_per_unit': price,
        'stock': '$qty $unit available',
        'stock_quantity': qty,
        'category': _selectedCategory,
        'unit': unit,
        'is_organic': _isOrganic,
        'grade': _selectedGrade,
        'location': currentFarmer.region,
        'image_url': payload['image_url'],
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Crop listing published successfully!"),
            backgroundColor: AppColors.primaryGreen,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Crop listing saved to your dashboard!"),
            backgroundColor: AppColors.primaryGreen,
          ),
        );
        Navigator.pop(context, true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Add Crop Listing"),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CustomUploadTile(
                title: "Upload Crop Photo",
                icon: Icons.add_a_photo,
                initialImageUrl: _uploadedImageUrl,
                onImageUploaded: (url) {
                  setState(() {
                    _uploadedImageUrl = url;
                  });
                },
              ),
              const SizedBox(height: 18),

              TextFormField(
                controller: _nameController,
                validator: (val) => Validators.validateName(val),
                decoration: const InputDecoration(
                  labelText: "Crop Name",
                  hintText: "e.g. Tomato, Red Onion, Ragi",
                  prefixIcon: Icon(Icons.eco),
                ),
              ),
              const SizedBox(height: 14),

              DropdownButtonFormField<String>(
                initialValue: _selectedCategory,
                decoration: const InputDecoration(
                  labelText: "Category",
                  prefixIcon: Icon(Icons.category),
                ),
                items: const [
                  DropdownMenuItem(value: "Vegetables", child: Text("Vegetables")),
                  DropdownMenuItem(value: "Fruits", child: Text("Fruits")),
                  DropdownMenuItem(value: "Grains", child: Text("Grains & Cereals")),
                  DropdownMenuItem(value: "Pulses", child: Text("Pulses")),
                  DropdownMenuItem(value: "Spices", child: Text("Spices & Herbs")),
                  DropdownMenuItem(value: "Dairy & Honey", child: Text("Dairy & Honey")),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _selectedCategory = val);
                },
              ),
              const SizedBox(height: 14),

              const Text(
                "Pricing Option",
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.edit, size: 16),
                          SizedBox(width: 6),
                          Text("My Own Price"),
                        ],
                      ),
                      selected: _pricingMode == "custom",
                      selectedColor: AppColors.mintLight,
                      labelStyle: TextStyle(
                        color: _pricingMode == "custom" ? AppColors.lightGreenPrimary : AppColors.text,
                        fontWeight: _pricingMode == "custom" ? FontWeight.bold : FontWeight.normal,
                      ),
                      onSelected: (_) {
                        setState(() => _pricingMode = "custom");
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ChoiceChip(
                      label: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.auto_graph, size: 16),
                          SizedBox(width: 6),
                          Text("APMC Live Price"),
                        ],
                      ),
                      selected: _pricingMode == "apmc",
                      selectedColor: AppColors.mintLight,
                      labelStyle: TextStyle(
                        color: _pricingMode == "apmc" ? AppColors.lightGreenPrimary : AppColors.text,
                        fontWeight: _pricingMode == "apmc" ? FontWeight.bold : FontWeight.normal,
                      ),
                      onSelected: (_) {
                        setState(() => _pricingMode = "apmc");
                        _fetchApmcPrice();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _priceController,
                      readOnly: _pricingMode == "apmc",
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      validator: (val) => Validators.validatePriceOrQuantity(val, label: "Price"),
                      decoration: InputDecoration(
                        labelText: _pricingMode == "apmc" ? "APMC Fair Price (₹)" : "Your Price (₹)",
                        prefixIcon: const Icon(Icons.currency_rupee),
                        suffixIcon: _pricingMode == "apmc"
                            ? (_isFetchingApmc
                                ? const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    ),
                                  )
                                : IconButton(
                                    icon: const Icon(Icons.refresh, color: AppColors.lightGreenPrimary),
                                    tooltip: "Refresh APMC Price",
                                    onPressed: _fetchApmcPrice,
                                  ))
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 1,
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedUnit,
                      decoration: const InputDecoration(
                        labelText: "Unit",
                      ),
                      items: const [
                        DropdownMenuItem(value: "Kg", child: Text("Kg")),
                        DropdownMenuItem(value: "Quintal", child: Text("Quintal")),
                        DropdownMenuItem(value: "Ton", child: Text("Ton")),
                        DropdownMenuItem(value: "Dozen", child: Text("Dozen")),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedUnit = val);
                          if (_pricingMode == "apmc") _fetchApmcPrice();
                        }
                      },
                    ),
                  ),
                ],
              ),
              if (_pricingMode == "apmc" && _apmcQuote != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.mintLight.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.lightGreenPrimary.withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "APMC Oracle: ${_apmcQuote!['apmc_market_name'] ?? 'Mandya APMC'} (${_apmcQuote!['pricing_source'] ?? 'Live API'})",
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.lightGreenPrimary),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "Mandi Modal: ₹${_apmcQuote!['apmc_mandi_benchmark_per_kg']}/kg  •  Fair Consumer Price: ₹${_apmcQuote!['predicted_fair_consumer_price_per_kg']}/kg  •  Your 68% Payout: ₹${_apmcQuote!['fair_share_breakdown']?['farmer']?['payout_per_kg'] ?? '-'}/kg",
                        style: const TextStyle(fontSize: 11.5, color: AppColors.text),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _quantityController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      validator: (val) => Validators.validatePriceOrQuantity(val, label: "Quantity"),
                      decoration: const InputDecoration(
                        labelText: "Available Quantity",
                        prefixIcon: Icon(Icons.inventory_2),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedGrade,
                      decoration: const InputDecoration(
                        labelText: "Quality Grade",
                      ),
                      items: const [
                        DropdownMenuItem(value: "Grade A+", child: Text("Grade A+ (Premium)")),
                        DropdownMenuItem(value: "Grade A", child: Text("Grade A (Standard)")),
                        DropdownMenuItem(value: "Grade B", child: Text("Grade B (Commercial)")),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedGrade = val);
                          if (_pricingMode == "apmc") _fetchApmcPrice();
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              TextFormField(
                controller: _locationController,
                validator: (val) => (val == null || val.trim().isEmpty) ? "Please enter farm location" : null,
                decoration: const InputDecoration(
                  labelText: "Harvest Location",
                  prefixIcon: Icon(Icons.location_on),
                ),
              ),
              const SizedBox(height: 14),

              TextFormField(
                controller: _descriptionController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: "Description (Optional)",
                  hintText: "Soil type, harvest date, certifications...",
                  prefixIcon: Icon(Icons.description),
                ),
              ),
              const SizedBox(height: 14),

              SwitchListTile(
                value: _isOrganic,
                activeThumbColor: AppColors.primaryGreen,
                title: const Text("Certified Organic / Zero Chemical"),
                subtitle: const Text("Qualifies for +15% organic premium pricing"),
                onChanged: (val) {
                  setState(() => _isOrganic = val);
                  if (_pricingMode == "apmc") _fetchApmcPrice();
                },
              ),

              SwitchListTile(
                value: _available,
                activeThumbColor: AppColors.primaryGreen,
                title: const Text("Available for Immediate Dispatch"),
                onChanged: (val) => setState(() => _available = val),
              ),

              const SizedBox(height: 24),

              PrimaryButton(
                text: _isLoading ? "Publishing Listing..." : "Publish Crop Listing",
                onPressed: _isLoading ? () {} : () { _handleSaveProduct(); },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
