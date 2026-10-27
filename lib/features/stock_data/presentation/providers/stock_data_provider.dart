import 'package:flutter/foundation.dart';
import '../../data/models/stock_data_model.dart';
import '../../data/services/mock_stock_data_service.dart';

class StockDataProvider extends ChangeNotifier {
  final _service = MockStockDataService();

  List<ProductStock> _allProducts = [];
  List<ProductStock> _filteredProducts = [];
  ProductStock? _selectedProduct;
  bool _isLoading = false;
  String? _error;
  String? _searchQuery;
  int _totalStock = 0;
  Map<String, int> _stockByBin = {};

  List<ProductStock> get allProducts => _allProducts;
  List<ProductStock> get filteredProducts => _filteredProducts;
  ProductStock? get selectedProduct => _selectedProduct;
  bool get isLoading => _isLoading;
  String? get error => _error;
  String? get searchQuery => _searchQuery;
  int get totalStock => _totalStock;
  Map<String, int> get stockByBin => _stockByBin;

  List<ProductStock> get lowStockProducts =>
      _allProducts.where((p) => p.isLowStock).toList();

  Future<void> loadAllProducts() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _allProducts = await _service.getAllProducts();
      _filteredProducts = _allProducts;
      _totalStock = await _service.getTotalWarehouseStock();
      _stockByBin = await _service.getStockByBin();
      _error = null;
    } catch (e) {
      _error = 'Failed to load products: $e';
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> searchProduct(String query) async {
    _searchQuery = query;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      if (query.isEmpty) {
        _filteredProducts = _allProducts;
      } else {
        _filteredProducts = await _service.searchProducts(query);
      }
      _error = null;
    } catch (e) {
      _error = 'Search failed: $e';
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> lookupByBarcode(String barcode) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final product = await _service.getProductStock(barcode);
      if (product != null) {
        _selectedProduct = product;
        _error = null;
      } else {
        _selectedProduct = null;
        _error = 'Product not found';
      }
    } catch (e) {
      _error = 'Lookup failed: $e';
      _selectedProduct = null;
    }

    _isLoading = false;
    notifyListeners();
  }

  void selectProduct(ProductStock product) {
    _selectedProduct = product;
    _error = null;
    notifyListeners();
  }

  void clearSelection() {
    _selectedProduct = null;
    _searchQuery = null;
    _filteredProducts = _allProducts;
    _error = null;
    notifyListeners();
  }
}
