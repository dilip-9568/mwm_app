import 'package:flutter/foundation.dart';
import '../../data/models/delivery_note_model.dart';
import '../../data/services/mock_delivery_note_service.dart';

class DeliveryNoteProvider extends ChangeNotifier {
  final _service = MockDeliveryNoteService();

  List<DeliveryNote> _deliveryNotes = [];
  bool _isLoading = false;
  String? _error;
  int _currentItemIndex = 0;
  late DeliveryNote _activeDeliveryNote;
  final Map<String, int> _reviewedItems = {};

  List<DeliveryNote> get deliveryNotes => _deliveryNotes;
  bool get isLoading => _isLoading;
  String? get error => _error;
  int get currentItemIndex => _currentItemIndex;
  DeliveryNote get activeDeliveryNote => _activeDeliveryNote;
  DeliveryNoteItem get currentItem =>
      _activeDeliveryNote.items[_currentItemIndex];
  Map<String, int> get reviewedItems => _reviewedItems;

  double get progressPercent =>
      (_currentItemIndex / _activeDeliveryNote.items.length) * 100;

  Future<void> loadDeliveryNotes() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _deliveryNotes = await _service.getEligiblePicklists();
      _error = null;
    } catch (e) {
      _error = 'Failed to load delivery notes: $e';
    }

    _isLoading = false;
    notifyListeners();
  }

  void selectDeliveryNote(DeliveryNote deliveryNote) {
    _activeDeliveryNote = deliveryNote;
    _currentItemIndex = 0;
    _reviewedItems.clear();
    notifyListeners();
  }

  void confirmItemReview(String itemId) {
    _reviewedItems[itemId] = 1;
    notifyListeners();
  }

  bool get isCurrentItemReviewed {
    return _reviewedItems.containsKey(currentItem.itemId);
  }

  void nextItem() {
    if (_currentItemIndex < _activeDeliveryNote.items.length - 1) {
      _currentItemIndex++;
      notifyListeners();
    }
  }

  void previousItem() {
    if (_currentItemIndex > 0) {
      _currentItemIndex--;
      notifyListeners();
    }
  }

  Future<bool> confirmDeliveryNote() async {
    try {
      final result =
          await _service.confirmDeliveryNote(_activeDeliveryNote.deliveryNoteId);
      if (result) {
        _reviewedItems.clear();
      }
      return result;
    } catch (e) {
      _error = 'Failed to confirm delivery note: $e';
      notifyListeners();
      return false;
    }
  }
}
