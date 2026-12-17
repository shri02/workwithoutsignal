import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class PhotoCaptureException implements Exception {
  const PhotoCaptureException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Abstracts capturing or choosing a shop-front photo and persisting it locally.
abstract interface class PhotoService {
  Future<String?> captureShopPhoto();
  Future<String?> pickShopPhotoFromGallery();
  Future<void> deletePhoto(String? path);
}

class LocalPhotoService implements PhotoService {
  LocalPhotoService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<String?> captureShopPhoto() => _pickAndPersist(ImageSource.camera);

  @override
  Future<String?> pickShopPhotoFromGallery() =>
      _pickAndPersist(ImageSource.gallery);

  Future<String?> _pickAndPersist(ImageSource source) async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 78,
      );
      if (picked == null) return null;

      final docsDir = await getApplicationDocumentsDirectory();
      final photosDir = Directory(p.join(docsDir.path, 'visit_photos'));
      if (!await photosDir.exists()) {
        await photosDir.create(recursive: true);
      }

      final ext = p.extension(picked.path).isEmpty
          ? '.jpg'
          : p.extension(picked.path);
      final fileName = 'shop_${DateTime.now().microsecondsSinceEpoch}$ext';
      final destinationPath = p.join(photosDir.path, fileName);

      await File(picked.path).copy(destinationPath);
      return destinationPath;
    } on PlatformException catch (e) {
      if (source == ImageSource.camera) {
        throw const PhotoCaptureException(
          'Camera is unavailable on this device. Try choosing from gallery instead.',
        );
      }
      throw PhotoCaptureException(
        e.message ?? 'Could not access photo library.',
      );
    }
  }

  @override
  Future<void> deletePhoto(String? path) async {
    if (path == null || path.isEmpty) return;
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }
}
