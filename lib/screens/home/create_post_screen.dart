import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import '../../app/theme/app_colors.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/feed_controller.dart';
import '../../models/post_model.dart';
import '../../widgets/authenticated_network_image.dart';
import 'reposition_image_screen.dart';

class CreatePostScreen extends StatefulWidget {
  final PostModel? editPost;
  final VoidCallback? onPostSuccess;

  const CreatePostScreen({super.key, this.editPost, this.onPostSuccess});

  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen> {
  final _contentController = TextEditingController();
  final FeedController _feedController = Get.find<FeedController>();
  final AuthController _authController = Get.find<AuthController>();
  final _personalFilterController = TextEditingController();
  
  final List<XFile> _selectedNewImages = [];
  final List<Alignment> _newImageAlignments = [];
  final List<double> _newImageScales = []; // New list for scales
  
  final List<PostPhoto> _existingPhotos = [];
  final List<String> _deletedImageUrls = [];

  bool _isSubmitting = false;
  String _visibility = 'public';
  List<String> _personalTerms = [];
  bool _personalFiltersDirty = false;

  bool get isEditMode => widget.editPost != null;

  @override
  void initState() {
    super.initState();
    if (isEditMode) {
      _contentController.text = widget.editPost!.content;
      _existingPhotos.addAll(widget.editPost!.photos);
      _visibility = widget.editPost!.visibility;
    }
    _loadContentFilters();
  }

  Future<void> _loadContentFilters() async {
    await _feedController.fetchContentFilters();
    if (!mounted) return;
    setState(() {
      _personalTerms = List<String>.from(
        _feedController.personalPostFilterTerms,
      );
    });
  }

  List<String> get _matchingBlockedTerms => _feedController
      .matchingContentFilterTerms(_contentController.text, [
        ..._feedController.globalContentFilterTerms,
        ..._personalTerms,
      ]);

  void _addPersonalTerm() {
    final term = _personalFilterController.text.trim().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    if (term.length < 2 || term.length > 120) {
      Get.snackbar('Invalid filter', 'Each term must contain 2 to 120 characters.');
      return;
    }
    if (_personalTerms.length >= 50) {
      Get.snackbar('Limit reached', 'You can save up to 50 personal filter terms.');
      return;
    }
    if (_personalTerms.any((item) => item.toLowerCase() == term.toLowerCase())) {
      return;
    }
    setState(() {
      _personalTerms.add(term);
      _personalFiltersDirty = true;
      _personalFilterController.clear();
    });
  }

  Future<bool> _savePersonalTerms() async {
    if (!_personalFiltersDirty) return true;
    final saved = await _feedController.savePersonalPostFilters(_personalTerms);
    if (!saved) {
      Get.snackbar(
        'Could not save filters',
        _feedController.lastContentError.value.isEmpty
            ? 'Please try again.'
            : _feedController.lastContentError.value,
        snackPosition: SnackPosition.BOTTOM,
      );
      return false;
    }
    _personalFiltersDirty = false;
    return true;
  }

  Future<void> _pickImages(ImageSource source) async {
    final ImagePicker picker = ImagePicker();
    try {
      final List<XFile> images;
      if (source == ImageSource.camera) {
        final image = await picker.pickImage(source: source);
        images = image == null ? [] : [image];
      } else {
        images = await picker.pickMultiImage();
      }
      if (images.isNotEmpty && mounted) {
        setState(() {
          _selectedNewImages.addAll(images);
          for (var _ in images) {
            _newImageAlignments.add(Alignment.center);
            _newImageScales.add(1.0);
          }
        });
      }
    } on PlatformException catch (error) {
      Get.snackbar(
        'Could not open camera or photos',
        error.message ?? 'Please check the app permissions and try again.',
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  void _handlePost() async {
    final content = _contentController.text.trim();
    if (content.isEmpty && _selectedNewImages.isEmpty && _existingPhotos.isEmpty) {
      Get.snackbar('Error', 'Please enter some text or add a photo');
      return;
    }
    if (_isSubmitting) return;

    setState(() => _isSubmitting = true);

    try {
      if (!await _savePersonalTerms()) return;
      if (_matchingBlockedTerms.isNotEmpty) {
        Get.snackbar(
          'Blocked text',
          'Remove this blocked word or phrase: ${_matchingBlockedTerms.first}',
        );
        return;
      }
      // Convert alignments and scales to JSON-friendly format
      final List<Map<String, double>> newAligns = [];
      for (int i = 0; i < _selectedNewImages.length; i++) {
        newAligns.add({
          'x': _newImageAlignments[i].x,
          'y': _newImageAlignments[i].y,
          'scale': _newImageScales[i],
        });
      }

      bool success = false;
      if (isEditMode) {
        // Map current alignments for all existing photos
        final Map<String, Map<String, double>> updatedExistingAligns = {};
        for (var photo in _existingPhotos) {
          updatedExistingAligns[photo.url] = {
            'x': photo.alignmentX, 
            'y': photo.alignmentY,
            'scale': photo.scale
          };
        }

        success = await _feedController.updatePostWithPhotos(
          postId: widget.editPost!.id,
          content: content,
          newImages: _selectedNewImages,
          newAlignments: newAligns,
          visibility: _visibility,
          deleteImageUrls: _deletedImageUrls,
          updateAlignments: updatedExistingAligns,
        );
      } else {
        success = await _feedController.createPost(
          content,
          _selectedNewImages,
          alignments: newAligns,
          visibility: _visibility,
        );
      }

      if (!mounted) return;

      if (success) {
        Get.snackbar(
          'Success',
          isEditMode ? 'Moment updated.' : 'Moment shared successfully!',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: AppColors.success,
          colorText: Colors.white,
          duration: const Duration(seconds: 2),
        );

        widget.onPostSuccess?.call();
        Get.offAllNamed('/home');
      } else {
        Get.snackbar(
          'Error',
          _feedController.lastContentError.value.isNotEmpty
              ? _feedController.lastContentError.value
              : isEditMode
                  ? 'Unable to update your moment. Please try again.'
                  : 'Unable to share your moment. Please try again.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: AppColors.error,
          colorText: Colors.white,
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  void dispose() {
    _contentController.dispose();
    _personalFilterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(isEditMode ? 'Edit Moment' : 'Create Moment'),
        actions: [
          TextButton(
            onPressed: _isSubmitting || _matchingBlockedTerms.isNotEmpty
                ? null
                : _handlePost,
            child: _isSubmitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                  )
                : const Text('Post', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Obx(() {
                  final photo = _authController.currentUser.value?.profilePhoto;
                  final photoUrl = photo != null ? _authController.getFullImageUrl(photo) : null;
                  return Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: photoUrl == null ? AppColors.primaryGradient : null,
                      shape: BoxShape.circle,
                    ),
                    child: ClipOval(
                      child: photoUrl != null
                          ? Image.network(
                              photoUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) => Container(
                                decoration: const BoxDecoration(gradient: AppColors.primaryGradient),
                                child: const Icon(Icons.person, size: 24, color: Colors.white),
                              ),
                            )
                          : const Icon(Icons.person, size: 24, color: Colors.white),
                    ),
                  );
                }),
                const SizedBox(width: 12),
                const Text('What\'s on your mind?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _contentController,
              maxLines: 4,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Share a moment... use #hashtags to trend!',
                border: InputBorder.none,
              ),
            ),
            if (_matchingBlockedTerms.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'This post contains blocked text: ${_matchingBlockedTerms.join(', ')}',
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                ),
              ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _visibility,
              decoration: const InputDecoration(
                labelText: 'Who can see this post?',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.visibility_outlined),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'public',
                  child: Text('Public'),
                ),
                DropdownMenuItem(
                  value: 'friends',
                  child: Text('Mutual followers'),
                ),
                DropdownMenuItem(
                  value: 'private',
                  child: Text('Only me'),
                ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _visibility = value);
              },
            ),
            const SizedBox(height: 12),
            ExpansionTile(
              leading: const Icon(Icons.filter_alt_outlined),
              title: Text(
                _personalTerms.isEmpty
                    ? 'Your personal post filters'
                    : 'Your personal post filters (${_personalTerms.length})',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Collapse to keep your post editor tidy',
                style: TextStyle(fontSize: 12),
              ),
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Posts containing these words or phrases will be blocked for your account.',
                    style: TextStyle(fontSize: 12, color: AppColors.textLight),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _personalFilterController,
                        maxLength: 120,
                        decoration: const InputDecoration(
                          hintText: 'Add a word or phrase',
                          counterText: '',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onSubmitted: (_) => _addPersonalTerm(),
                      ),
                    ),
                    IconButton(
                      onPressed: _addPersonalTerm,
                      icon: const Icon(Icons.add_circle_outline),
                      tooltip: 'Add personal filter',
                    ),
                  ],
                ),
                if (_personalTerms.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 0,
                    children: _personalTerms
                        .map(
                          (term) => InputChip(
                            label: Text(term),
                            onDeleted: () => setState(() {
                              _personalTerms.remove(term);
                              _personalFiltersDirty = true;
                            }),
                          ),
                        )
                        .toList(),
                  ),
                if (_personalFiltersDirty)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () async {
                        if (await _savePersonalTerms() && mounted) {
                          setState(() {});
                        }
                      },
                      icon: const Icon(Icons.save_outlined, size: 18),
                      label: const Text('Save filters'),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickImages(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Take photo'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickImages(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Add photos'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            
            if (_selectedNewImages.isNotEmpty || _existingPhotos.isNotEmpty)
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3, crossAxisSpacing: 10, mainAxisSpacing: 10,
                ),
                itemCount: _existingPhotos.length + _selectedNewImages.length,
                itemBuilder: (context, index) {
                  if (index < _existingPhotos.length) {
                    final photo = _existingPhotos[index];
                    return _ImagePreviewCard(
                      url: _authController.getFullImageUrl(
                        photo.protectedUrl ?? photo.url,
                      ),
                      alignment: photo.alignment,
                      onTap: () async {
                        final result = await Get.to(() => RepositionImageScreen(
                          imageUrl: _authController.getFullImageUrl(
                            photo.protectedUrl ?? photo.url,
                          ),
                          initialAlignment: photo.alignment,
                          initialScale: photo.scale,
                        ));
                        if (!mounted) return;
                        if (result is RepositionResult) {
                          setState(() {
                            _existingPhotos[index] = PostPhoto(
                              url: photo.url,
                              protectedUrl: photo.protectedUrl,
                              alignmentX: result.alignment.x,
                              alignmentY: result.alignment.y,
                              scale: result.scale,
                            );
                          });
                        }
                      },
                      onRemove: () {
                        setState(() {
                          _deletedImageUrls.add(photo.url);
                          _existingPhotos.removeAt(index);
                        });
                      },
                    );
                  } else {
                    final localIndex = index - _existingPhotos.length;
                    final xfile = _selectedNewImages[localIndex];
                    return _ImagePreviewCard(
                      file: File(xfile.path),
                      alignment: _newImageAlignments[localIndex],
                      onTap: () async {
                        final result = await Get.to(() => RepositionImageScreen(
                          imageFile: File(xfile.path),
                          initialAlignment: _newImageAlignments[localIndex],
                          initialScale: _newImageScales[localIndex],
                        ));
                        if (!mounted) return;
                        if (result is RepositionResult) {
                          setState(() {
                            _newImageAlignments[localIndex] = result.alignment;
                            _newImageScales[localIndex] = result.scale;
                          });
                        }
                      },
                      onRemove: () {
                        setState(() {
                          _selectedNewImages.removeAt(localIndex);
                          _newImageAlignments.removeAt(localIndex);
                          _newImageScales.removeAt(localIndex);
                        });
                      },
                    );
                  }
                },
              ),

            const SizedBox(height: 20),
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Text(
                'Tip: Tap a photo to adjust its focus area.',
                style: TextStyle(fontSize: 12, color: AppColors.textLight),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImagePreviewCard extends StatelessWidget {
  final String? url;
  final File? file;
  final Alignment alignment;
  final VoidCallback onRemove;
  final VoidCallback? onTap;

  const _ImagePreviewCard({this.url, this.file, required this.alignment, required this.onRemove, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        GestureDetector(
          onTap: onTap,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: double.infinity,
              height: double.infinity,
              color: AppColors.border.withValues(alpha: 0.2),
              child: url != null
                  ? AuthenticatedNetworkImage(
                      url: url!,
                      fit: BoxFit.cover,
                      alignment: alignment,
                    )
                  : (kIsWeb ? Image.network(file!.path, fit: BoxFit.cover, alignment: alignment) : Image.file(file!, fit: BoxFit.cover, alignment: alignment)),
            ),
          ),
        ),
        Positioned(
          top: 5,
          right: 5,
          child: GestureDetector(
            onTap: onRemove,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
              child: const Icon(Icons.close, color: Colors.white, size: 16),
            ),
          ),
        ),
      ],
    );
  }
}
