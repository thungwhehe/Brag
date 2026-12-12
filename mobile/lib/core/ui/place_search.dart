import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../data/goong_service.dart';
import '../models.dart';
import 'theme.dart';

class PlaceSearch extends ConsumerStatefulWidget {
  const PlaceSearch({
    super.key,
    required this.onSelected,
    required this.pickup,
    this.place,
    this.onEditingChanged,
    this.onFocused,
  });
  final void Function(Place) onSelected;
  final bool pickup;
  final Place? place;
  final ValueChanged<bool>? onEditingChanged;
  final VoidCallback? onFocused;
  @override
  ConsumerState<PlaceSearch> createState() => _PlaceSearchState();
}

class _PlaceSearchState extends ConsumerState<PlaceSearch> {
  final _text = TextEditingController();
  Timer? _debounce;
  int _version = 0;
  List<GoongSuggestion> _results = [];
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _text.text = widget.place?.label ?? '';
  }

  @override
  void didUpdateWidget(covariant PlaceSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.place != oldWidget.place) {
      ++_version;
      _debounce?.cancel();
      _text.text = widget.place?.label ?? '';
      _results = [];
      _error = null;
      _busy = false;
    }
  }

  void _search(String input) {
    widget.onEditingChanged?.call(input.trim() != (widget.place?.label ?? ''));
    _debounce?.cancel();
    final version = ++_version;
    setState(() {
      _results = [];
      _error = null;
      _busy = false;
    });
    if (input.trim().length < 3) return;
    _debounce = Timer(const Duration(milliseconds: 500), () async {
      setState(() => _busy = true);
      try {
        final results = await ref.read(goongProvider).autocomplete(input);
        if (mounted && version == _version) {
          setState(() {
            _results = results;
            _busy = false;
            if (results.isEmpty) _error = 'Không tìm thấy địa điểm.';
          });
        }
      } catch (e) {
        if (mounted && version == _version) {
          setState(() {
            _busy = false;
            _error = e is AppFailure ? e.message : 'Không đọc được địa điểm.';
          });
        }
      }
    });
  }

  Future<void> _select(GoongSuggestion suggestion) async {
    _debounce?.cancel();
    final version = ++_version;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final place = await ref.read(goongProvider).detail(suggestion);
      if (!mounted || version != _version) return;
      widget.onSelected(place);
      widget.onEditingChanged?.call(false);
      _text.text = place.label;
      setState(() {
        _results = [];
        _busy = false;
      });
    } catch (e) {
      if (mounted && version == _version) {
        setState(() {
          _busy = false;
          _error = e is AppFailure ? e.message : 'Không đọc được địa điểm.';
        });
      }
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _text,
        onChanged: _search,
        onTap: widget.onFocused,
        decoration: InputDecoration(
          labelText: widget.pickup
              ? 'Tìm địa chỉ điểm đón'
              : 'Tìm địa chỉ điểm đến',
          hintText: 'Tên quán, bệnh viện, đường hoặc ngõ',
          prefixIconColor: widget.pickup ? brandGreen : ink,
          prefixIcon: Icon(
            widget.pickup
                ? Icons.radio_button_checked
                : Icons.location_on_outlined,
          ),
          suffixIcon: _text.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Xóa địa chỉ',
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _text.clear();
                    _search('');
                  },
                ),
        ),
      ),
      if (widget.place?.address case final address?
          when _text.text == widget.place?.label)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.place_outlined),
          title: Text(widget.place!.name ?? 'Địa điểm đã chọn'),
          subtitle: Text(address),
        ),
      if (widget.place?.name case final name?
          when widget.pickup &&
              _text.text == widget.place?.label &&
              RegExp(
                r'bệnh viện|sân bay|đại học|bến xe|trung tâm thương mại',
                caseSensitive: false,
              ).hasMatch(name) &&
              !name.toLowerCase().contains('cổng'))
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.search),
            label: const Text('Tìm cổng đón'),
            onPressed: () {
              final query = 'Cổng $name';
              _text.value = TextEditingValue(
                text: query,
                selection: TextSelection.collapsed(offset: query.length),
              );
              _search(query);
            },
          ),
        ),
      if (_busy) const LinearProgressIndicator(),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      ..._results
          .take(5)
          .map(
            (p) => Material(
              color: Colors.transparent,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.place_outlined),
                title: Text(p.name ?? p.description),
                subtitle: p.name != null && p.address != null
                    ? Text(p.address!)
                    : null,
                onTap: _busy ? null : () => _select(p),
              ),
            ),
          ),
    ],
  );
}
