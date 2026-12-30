import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/backend.dart';
import '../../l10n/app_localizations.dart';

class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({this.id, super.key});

  final String? id;

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _price = TextEditingController();
  final _locationName = TextEditingController();
  final _lat = TextEditingController(text: '34.5553');
  final _lng = TextEditingController(text: '69.2075');
  final _picker = ImagePicker();
  final List<Uint8List> _images = [];
  final List<String> _imageNames = [];
  final List<String> _existingPhotos = [];
  String _category = 'Other';
  String _propertyType = 'Land';
  String _propertyTransaction = 'For sale';
  String _condition = 'Used';
  String _currency = 'AFN';
  bool _busy = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.id != null) {
      _loadProduct();
    }
  }

  Future<void> _loadProduct() async {
    setState(() => _loading = true);
    try {
      final item = await const ProductRepository().get(widget.id!);
      if (item['seller_id'] != supabase.auth.currentUser?.id) {
        throw StateError('You can only edit your own listing.');
      }
      _title.text = item['title'] as String;
      _description.text = item['description'] as String;
      _price.text = item['price'].toString();
      _locationName.text = item['location_name'] as String? ?? '';
      _lat.text = item['latitude'].toString();
      _lng.text = item['longitude'].toString();
      _currency = item['currency'] as String;
      _category = item['category'] as String;
      _propertyType = item['property_type'] as String? ?? 'Land';
      _propertyTransaction = item['property_transaction'] as String? ?? 'For sale';
      _condition = item['condition'] as String;
      _existingPhotos.addAll((item['photos'] as List).cast<String>());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _title,
      _description,
      _price,
      _locationName,
      _lat,
      _lng,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickImages() async {
    final selected = await _picker.pickMultiImage(imageQuality: 82);
    for (final image
        in selected.take(8 - _images.length - _existingPhotos.length)) {
      _images.add(await image.readAsBytes());
      _imageNames.add(image.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_'));
    }
    if (mounted) setState(() {});
  }

  Future<void> _openMap() async {
    final initial = LatLng(
      double.tryParse(_lat.text) ?? 34.5553,
      double.tryParse(_lng.text) ?? 69.2075,
    );
    final selected = await showDialog<LatLng>(
      context: context,
      builder: (context) => _LocationPicker(initial: initial),
    );
    if (selected != null) {
      _lat.text = selected.latitude.toStringAsFixed(6);
      _lng.text = selected.longitude.toStringAsFixed(6);
    }
  }

  Future<void> _save({required bool publish}) async {
    if (!_form.currentState!.validate()) return;
    if (publish && _images.isEmpty && _existingPhotos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least one product photo.')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      requireBackend();
      final photos = List<String>.from(_existingPhotos);
      for (var index = 0; index < _images.length; index++) {
        photos.add(await const ProductRepository()
            .uploadImage(_images[index], _imageNames[index]));
      }
      final values = <String, dynamic>{
        'title': _title.text.trim(),
        'description': _description.text.trim(),
        'price': num.parse(_price.text.trim()),
        'location_name': _locationName.text.trim(),
        'currency': _currency,
        'category': _category,
        'property_type':
            _category == 'Real Estate' ? _propertyType : null,
        'property_transaction':
            _category == 'Real Estate' ? _propertyTransaction : null,
        'condition': _condition,
        'latitude': double.parse(_lat.text),
        'longitude': double.parse(_lng.text),
        'photos': photos,
        'status': publish ? 'published' : 'draft',
      };
      await const ProductRepository().save(values, id: widget.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(publish ? 'Your listing is published.' : 'Draft saved.'),
        ),
      );
      context.go('/');
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.id == null ? l10n.sell : 'Edit listing')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                TextFormField(
                  controller: _title,
                  maxLength: 100,
                  decoration: InputDecoration(labelText: l10n.title),
                  validator: (value) => value == null || value.trim().length < 3
                      ? 'Enter a title with at least 3 characters'
                      : null,
                ),
                const SizedBox(height: 12),
                if (_category == 'Real Estate') ...[
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _propertyType,
                          decoration:
                              const InputDecoration(labelText: 'Property type'),
                          items: const [
                            DropdownMenuItem(value: 'Land', child: Text('Land')),
                            DropdownMenuItem(
                              value: 'Apartment',
                              child: Text('Apartment'),
                            ),
                            DropdownMenuItem(value: 'House', child: Text('House')),
                            DropdownMenuItem(
                              value: 'Commercial property',
                              child: Text('Commercial property'),
                            ),
                          ],
                          onChanged: (value) => setState(
                            () => _propertyType = value ?? 'Land',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _propertyTransaction,
                          decoration:
                              const InputDecoration(labelText: 'Offering'),
                          items: const [
                            DropdownMenuItem(
                              value: 'For sale',
                              child: Text('For sale'),
                            ),
                            DropdownMenuItem(
                              value: 'For rent',
                              child: Text('For rent'),
                            ),
                          ],
                          onChanged: (value) => setState(
                            () => _propertyTransaction = value ?? 'For sale',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _description,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 5000,
                  decoration: InputDecoration(labelText: l10n.description),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a description'
                      : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _price,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(labelText: l10n.price),
                        validator: (value) {
                          final price = num.tryParse(value ?? '');
                          return price == null || price <= 0
                              ? 'Enter a price greater than zero'
                              : null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _currency,
                        decoration:
                            InputDecoration(labelText: l10n.currency),
                        items: const [
                          DropdownMenuItem(value: 'AFN', child: Text('AFN')),
                          DropdownMenuItem(value: 'USD', child: Text('USD')),
                        ],
                        onChanged: (value) =>
                            setState(() => _currency = value ?? 'AFN'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _category,
                        decoration:
                            InputDecoration(labelText: l10n.categories),
                        items: [
                          for (final value in const [
                            'Electronics',
                            'Home',
                            'Vehicles',
                            'Fashion',
                            'Other',
                            'Real Estate',
                          ])
                            DropdownMenuItem<String>(
                                value: value, child: Text(value)),
                        ],
                        onChanged: (value) =>
                            setState(() => _category = value ?? 'Other'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _condition,
                        decoration:
                            InputDecoration(labelText: l10n.condition),
                        items: const [
                          DropdownMenuItem(
                              value: 'New', child: Text('New')),
                          DropdownMenuItem(
                              value: 'Used', child: Text('Used')),
                        ],
                        onChanged: (value) =>
                            setState(() => _condition = value ?? 'Used'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: _images.length + _existingPhotos.length >= 8
                      ? null
                      : _pickImages,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label:
                      Text('Add photos (${_images.length + _existingPhotos.length}/8)'),
                ),
                if (_existingPhotos.isNotEmpty)
                  SizedBox(
                    height: 94,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (var i = 0; i < _existingPhotos.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Stack(
                              children: [
                                Image.network(_existingPhotos[i],
                                    width: 94, height: 94, fit: BoxFit.cover),
                                Positioned(
                                  right: 0,
                                  top: 0,
                                  child: IconButton.filledTonal(
                                    onPressed: () => setState(
                                        () => _existingPhotos.removeAt(i)),
                                    icon: const Icon(Icons.close, size: 16),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                if (_images.isNotEmpty)
                  SizedBox(
                    height: 94,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (var i = 0; i < _images.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Stack(
                              children: [
                                Image.memory(_images[i],
                                    width: 94, height: 94, fit: BoxFit.cover),
                                Positioned(
                                  right: 0,
                                  top: 0,
                                  child: IconButton.filledTonal(
                                    onPressed: () => setState(() {
                                      _images.removeAt(i);
                                      _imageNames.removeAt(i);
                                    }),
                                    icon: const Icon(Icons.close, size: 16),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 18),
                Text(l10n.location,
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _locationName,
                  maxLength: 160,
                  decoration:
                      const InputDecoration(labelText: 'City or area'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a city or area'
                      : null,
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _lat,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true, signed: true),
                        decoration: const InputDecoration(labelText: 'Latitude'),
                        validator: _validateLatitude,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _lng,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true, signed: true),
                        decoration:
                            const InputDecoration(labelText: 'Longitude'),
                        validator: _validateLongitude,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _openMap,
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Choose pin on map'),
                ),
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: Text(
                      'Before publishing: the selected product location pin '
                      'will be visible to buyers. Do not select your home or '
                      'personal profile location unless it is the product pickup location.',
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _busy ? null : () => _save(publish: true),
                  child: _busy
                      ? const CircularProgressIndicator()
                      : Text(widget.id == null ? l10n.publish : 'Save changes'),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _save(publish: false),
                  child: Text(l10n.draft),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String? _validateLatitude(String? value) {
    final number = double.tryParse(value ?? '');
    return number == null || number < -90 || number > 90
        ? 'Enter latitude from -90 to 90'
        : null;
  }

  String? _validateLongitude(String? value) {
    final number = double.tryParse(value ?? '');
    return number == null || number < -180 || number > 180
        ? 'Enter longitude from -180 to 180'
        : null;
  }
}

class _LocationPicker extends StatefulWidget {
  const _LocationPicker({required this.initial});
  final LatLng initial;

  @override
  State<_LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends State<_LocationPicker> {
  late LatLng _selected = widget.initial;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Choose product location'),
        content: SizedBox(
          width: 600,
          height: 420,
          child: GoogleMap(
            initialCameraPosition:
                CameraPosition(target: _selected, zoom: 12),
            onTap: (position) => setState(() => _selected = position),
            markers: {
              Marker(
                markerId: const MarkerId('listing'),
                position: _selected,
                draggable: true,
                onDragEnd: (position) =>
                    setState(() => _selected = position),
              ),
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _selected),
            child: const Text('Use this pin'),
          ),
        ],
      );
}
