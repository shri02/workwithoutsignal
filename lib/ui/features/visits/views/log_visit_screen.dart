import 'dart:io';

import 'package:flutter/material.dart';
import 'package:works_without_signal/data/services/photo_service.dart';
import 'package:works_without_signal/data/services/visit_sync_api.dart';
import 'package:works_without_signal/domain/models/visit.dart';
import 'package:works_without_signal/ui/core/app_theme.dart';
import 'package:works_without_signal/ui/features/visits/view_models/today_visits_view_model.dart';

class LogVisitScreen extends StatefulWidget {
  const LogVisitScreen({
    super.key,
    required this.viewModel,
    required this.photoService,
  });

  final TodayVisitsViewModel viewModel;
  final PhotoService photoService;

  @override
  State<LogVisitScreen> createState() => _LogVisitScreenState();
}

class _LogVisitScreenState extends State<LogVisitScreen> {
  final _formKey = GlobalKey<FormState>();
  final _shopNameController = TextEditingController();
  final _noteController = TextEditingController();

  VisitOutcome _selectedOutcome = VisitOutcome.orderPlaced;
  String? _photoPath;
  bool _isSaving = false;
  bool _isPickingPhoto = false;

  @override
  void dispose() {
    _shopNameController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _attachPhoto({required bool fromCamera}) async {
    if (_isPickingPhoto) return;
    setState(() => _isPickingPhoto = true);

    try {
      final path = fromCamera
          ? await widget.photoService.captureShopPhoto()
          : await widget.photoService.pickShopPhotoFromGallery();
      if (path != null && mounted) {
        if (_photoPath != null) {
          await widget.photoService.deletePhoto(_photoPath);
        }
        setState(() => _photoPath = path);
      }
    } on PhotoCaptureException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingPhoto = false);
      }
    }
  }

  Future<void> _removePhoto() async {
    final existing = _photoPath;
    setState(() => _photoPath = null);
    await widget.photoService.deletePhoto(existing);
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false) || _isSaving) {
      return;
    }

    setState(() => _isSaving = true);
    try {
      final visit = await widget.viewModel.logVisit(
        shopName: _shopNameController.text,
        outcome: _selectedOutcome,
        note: _noteController.text,
        photoPath: _photoPath,
      );
      if (mounted) {
        Navigator.of(context).pop(visit);
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOffline =
        widget.viewModel.networkMode == NetworkSimulationMode.offline;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Log Visit',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isOffline)
                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.pendingColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppTheme.pendingColor.withValues(alpha: 0.35),
                          ),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.wifi_off,
                              color: AppTheme.pendingColor,
                              size: 20,
                            ),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'No signal right now — this visit will be saved on your phone and synced automatically later.',
                                style: TextStyle(
                                  color: AppTheme.pendingColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Text(
                      'Shop name',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      key: const Key('shop_name_field'),
                      controller: _shopNameController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'e.g. Corner Mart',
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter the shop name';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Outcome',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: VisitOutcome.values.map((outcome) {
                        return ChoiceChip(
                          label: Text(outcome.label),
                          selected: _selectedOutcome == outcome,
                          onSelected: (_) {
                            setState(() => _selectedOutcome = outcome);
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Note',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      key: const Key('visit_note_field'),
                      controller: _noteController,
                      minLines: 3,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'Stock levels, owner feedback, next follow-up...',
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Shop front photo (optional)',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 8),
                    if (_photoPath != null && File(_photoPath!).existsSync())
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.file(
                              File(_photoPath!),
                              height: 180,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            top: 8,
                            right: 8,
                            child: IconButton.filledTonal(
                              onPressed: _removePhoto,
                              icon: const Icon(Icons.close),
                              tooltip: 'Remove photo',
                            ),
                          ),
                        ],
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _isPickingPhoto
                                  ? null
                                  : () => _attachPhoto(fromCamera: true),
                              icon: const Icon(Icons.camera_alt_outlined),
                              label: const Text('Take Photo'),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 48),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _isPickingPhoto
                                  ? null
                                  : () => _attachPhoto(fromCamera: false),
                              icon: const Icon(Icons.photo_library_outlined),
                              label: const Text('Gallery'),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 48),
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: FilledButton(
                  key: const Key('save_visit_button'),
                  onPressed: _isSaving ? null : _submit,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(isOffline ? 'Save Offline' : 'Save Visit'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
