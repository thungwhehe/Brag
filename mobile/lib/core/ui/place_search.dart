import 'dart:async';

import 'package:uuid/uuid.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../data/goong_service.dart';
import '../models.dart';
import 'theme.dart';
import 'widgets.dart';

class PlaceSearch extends ConsumerStatefulWidget {
  const PlaceSearch({
    super.key,
    required this.onSelected,
    required this.pickup,
    this.place,
    this.onEditingChanged,
    this.onFocused,
    this.near,
  });
  final void Function(Place) onSelected;
  final bool pickup;
  final Place? place, near;
  final ValueChanged<bool>? onEditingChanged;
  final VoidCallback? onFocused;
  @override
  ConsumerState<PlaceSearch> createState() => _PlaceSearchState();
}

class _PlaceSearchState extends ConsumerState<PlaceSearch> {
  final _text = TextEditingController();
  Timer? _debounce;
  String? _token;
  int _version = 0;
  List<GoongSuggestion> _results = [];
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _text.text = widget.place?.shortLabel ?? '';
  }

  @override
  void didUpdateWidget(covariant PlaceSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.place != oldWidget.place) {
      ++_version;
      _token = null;
      _debounce?.cancel();
      _text.text = widget.place?.shortLabel ?? '';
      _results = [];
      _error = null;
      _busy = false;
    }
  }

  void _search(String input) {
    widget.onEditingChanged?.call(
      input.trim() != (widget.place?.shortLabel ?? ''),
    );
    _debounce?.cancel();
    final version = ++_version;
    setState(() {
      _results = [];
      _error = null;
      _busy = false;
    });
    if (input.trim().isEmpty) _token = null;
    if (input.trim().length < 3) return;
    _debounce = Timer(const Duration(milliseconds: 500), () async {
      setState(() => _busy = true);
      try {
        final results = await ref
            .read(goongProvider)
            .autocomplete(
              input,
              near: widget.near,
              token: _token ??= const Uuid().v4(),
              radius: widget.pickup ? 50 : null,
            );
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
      final service = ref.read(goongProvider);
      var choice = suggestion;
      if (suggestion.hasChildren) {
        List<GoongSuggestion> gates = [];
        try {
          gates = await service.children(suggestion);
        } on AppFailure {
          /* Parent remains usable when gates are unavailable. */
        }
        if (!mounted || version != _version) return;
        if (gates.isNotEmpty) {
          FocusScope.of(context).unfocus();
          setState(() => _busy = false);
          final selected = await showModalBottomSheet<GoongSuggestion>(
            context: context,
            useSafeArea: true,
            builder: (context) => PointerInterceptor(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                children: [
                  Text(
                    widget.pickup ? 'Chọn cổng đón' : 'Chọn lối vào',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  for (final gate in gates)
                    ListTile(
                      leading: const Icon(
                        Icons.meeting_room_outlined,
                        color: brandGreen,
                      ),
                      title: Text(gate.name ?? gate.description),
                      subtitle: gate.address == null
                          ? null
                          : Text(gate.address!),
                      onTap: () => Navigator.pop(context, gate),
                    ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, suggestion),
                    child: const Text('Dùng địa điểm chính'),
                  ),
                ],
              ),
            ),
          );
          if (!mounted || version != _version) return;
          if (selected == null) {
            setState(() => _busy = false);
            return;
          }
          setState(() => _busy = true);
          choice = selected;
        }
      }
      _token = null;
      final place = await service.detail(choice);
      if (!mounted || version != _version) return;
      FocusScope.of(context).unfocus();
      widget.onSelected(place);
      widget.onEditingChanged?.call(false);
      _text.text = place.shortLabel;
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
          // The same markers as the route on the map.
          prefixIcon: SizedBox(
            width: 44,
            child: Center(child: RouteDot(destination: !widget.pickup)),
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
          when _text.text == widget.place?.shortLabel &&
              widget.place?.shortLabel != address)
        Padding(
          padding: const EdgeInsets.only(top: 6, left: 4),
          child: Text(
            address,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: muted, fontSize: 13),
          ),
        ),
      if (widget.place?.name case final name?
          when widget.pickup &&
              _text.text == widget.place?.shortLabel &&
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
                trailing: p.hasChildren
                    ? const Icon(Icons.chevron_right)
                    : p.distance != null
                    ? Text(
                        p.distance! < 1000
                            ? '${p.distance!.round()} m'
                            : '${(p.distance! / 1000).toStringAsFixed(1)} km',
                      )
                    : null,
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
