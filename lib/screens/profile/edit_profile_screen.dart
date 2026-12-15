import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_text_styles.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/loading_overlay.dart';
import '../../controllers/auth_controller.dart';
import '../../models/user_model.dart';
import '../../models/profile_appearance.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  static const _maritalStatusLabels = {
    'single': 'Single',
    'in_relationship': 'In a relationship',
    'married': 'Married',
    'divorced': 'Divorced',
    'widowed': 'Widowed',
    'other': 'Other',
  };

  final _formKey = GlobalKey<FormState>();
  final AuthController _authController = Get.find<AuthController>();

  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _bioController;
  late TextEditingController _locationController;
  late TextEditingController _educationController;
  late TextEditingController _heightController;
  late TextEditingController _interestsController;
  
  double? _latitude;
  double? _longitude;
  bool _isDetectingLocation = false;
  
  String? _selectedGender;
  String? _selectedMaritalStatus;
  DateTime? _selectedDate;
  bool _showEducation = false;
  bool _showHeight = false;
  bool _showMaritalStatus = false;
  bool _showInterests = false;
  String _profileTheme = 'classic';
  String _profileEffect = 'none';
  bool _isLoadingProfileDetails = true;
  bool _profileDetailsLoaded = false;

  @override
  void initState() {
    super.initState();
    final user = _authController.currentUser.value;
    _nameController = TextEditingController(text: user?.fullName);
    _phoneController = TextEditingController(text: user?.phone);
    _bioController = TextEditingController(text: user?.bio);
    _locationController = TextEditingController(text: user?.location);
    _educationController = TextEditingController();
    _heightController = TextEditingController();
    _interestsController = TextEditingController();
    _latitude = double.tryParse(user?.latitude ?? '');
    _longitude = double.tryParse(user?.longitude ?? '');
    _selectedGender = user?.gender;
    
    if (user?.dateOfBirth != null) {
      try {
        _selectedDate = DateTime.parse(user!.dateOfBirth!);
      } catch (_) {}
    }
    _loadProfileDetails();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _bioController.dispose();
    _locationController.dispose();
    _educationController.dispose();
    _heightController.dispose();
    _interestsController.dispose();
    super.dispose();
  }

  Future<void> _loadProfileDetails() async {
    final userId = _authController.currentUser.value?.id;
    if (userId == null) {
      _isLoadingProfileDetails = false;
      return;
    }

    setState(() => _isLoadingProfileDetails = true);
    UserModel? profile;
    try {
      profile = await _authController.fetchUserProfile(userId);
    } catch (error) {
      debugPrint('Could not load profile details: $error');
    }
    if (!mounted) return;
    setState(() {
      _isLoadingProfileDetails = false;
      _profileDetailsLoaded = profile != null;
      if (profile != null) {
        _educationController.text = profile.education ?? '';
        _heightController.text = profile.heightCm?.toString() ?? '';
        _interestsController.text = profile.interests ?? '';
        _selectedMaritalStatus = profile.maritalStatus;
        _showEducation = profile.showEducation;
        _showHeight = profile.showHeight;
        _showMaritalStatus = profile.showMaritalStatus;
        _showInterests = profile.showInterests;
        _profileTheme = profile.profileTheme;
        _profileEffect = profile.profileEffect;
      }
    });
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime(2000),
      firstDate: DateTime(1950),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.primary,
              onPrimary: Colors.white,
              onSurface: AppColors.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (!mounted) return;
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  void _handleSave() async {
    if (_formKey.currentState!.validate()) {
      final success = await _authController.updateProfile(
        fullName: _nameController.text.trim(),
        phone: _phoneController.text.trim(),
        bio: _bioController.text.trim(),
        location: _locationController.text.trim(),
        gender: _selectedGender,
        dateOfBirth: _selectedDate != null 
            ? DateFormat('yyyy-MM-dd').format(_selectedDate!) 
            : null,
        latitude: _latitude,
        longitude: _longitude,
        education: _educationController.text.trim().isEmpty
            ? null
            : _educationController.text.trim(),
        heightCm: int.tryParse(_heightController.text.trim()),
        maritalStatus: _selectedMaritalStatus,
        interests: _interestsController.text.trim().isEmpty
            ? null
            : _interestsController.text.trim(),
        showEducation: _showEducation,
        showHeight: _showHeight,
        showMaritalStatus: _showMaritalStatus,
        showInterests: _showInterests,
        profileTheme: _profileTheme,
        profileEffect: _profileEffect,
        updateProfileDetails: _profileDetailsLoaded,
      );

      if (success) {
        Get.back();
      }
    }
  }

  Widget _buildProfileDetailsEditor() {
    if (_isLoadingProfileDetails) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (!_profileDetailsLoaded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Could not load profile details. Retry before editing them.'.tr,
            style: const TextStyle(color: AppColors.error),
          ),
          TextButton.icon(
            onPressed: _loadProfileDetails,
            icon: const Icon(Icons.refresh),
            label: Text('Try again'.tr),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Each detail is optional. Public-profile visitors only see fields you enable; private-profile settings still apply.'
              .tr,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 12),
        CustomTextField(
          label: 'Education'.tr,
          hint: 'School, degree, or field of study'.tr,
          controller: _educationController,
          prefixIcon: Icons.school_outlined,
          validator: (value) => value != null && value.length > 160
              ? 'Education must be 160 characters or fewer.'.tr
              : null,
        ),
        _buildVisibilityToggle(
          'Show education publicly',
          _showEducation,
          (value) => setState(() => _showEducation = value),
        ),
        const SizedBox(height: 12),
        CustomTextField(
          label: 'Height (cm)'.tr,
          hint: 'For example, 170'.tr,
          controller: _heightController,
          prefixIcon: Icons.height,
          keyboardType: TextInputType.number,
          validator: (value) {
            if (value == null || value.trim().isEmpty) return null;
            final height = int.tryParse(value.trim());
            if (height == null || height < 100 || height > 250) {
              return 'Enter a height from 100 to 250 cm.'.tr;
            }
            return null;
          },
        ),
        _buildVisibilityToggle(
          'Show height publicly',
          _showHeight,
          (value) => setState(() => _showHeight = value),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: _selectedMaritalStatus,
          decoration: InputDecoration(
            labelText: 'Marital status'.tr,
            prefixIcon: const Icon(Icons.favorite_outline),
            suffixIcon: _selectedMaritalStatus == null
                ? null
                : IconButton(
                    tooltip: 'Clear'.tr,
                    onPressed: () =>
                        setState(() => _selectedMaritalStatus = null),
                    icon: const Icon(Icons.clear),
                  ),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.border),
            ),
          ),
          items: _maritalStatusLabels.entries
              .map(
                (entry) => DropdownMenuItem(
                  value: entry.key,
                  child: Text(entry.value.tr),
                ),
              )
              .toList(),
          onChanged: (value) => setState(() => _selectedMaritalStatus = value),
        ),
        _buildVisibilityToggle(
          'Show marital status publicly',
          _showMaritalStatus,
          (value) => setState(() => _showMaritalStatus = value),
        ),
        const SizedBox(height: 12),
        CustomTextField(
          label: 'Interests'.tr,
          hint: 'Separate interests with commas'.tr,
          controller: _interestsController,
          prefixIcon: Icons.interests_outlined,
          maxLines: 2,
          validator: (value) => value != null && value.length > 500
              ? 'Interests must be 500 characters or fewer.'.tr
              : null,
        ),
        _buildVisibilityToggle(
          'Show interests publicly',
          _showInterests,
          (value) => setState(() => _showInterests = value),
        ),
        const SizedBox(height: 24),
        Text(
          'Profile appearance'.tr,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Choose a theme and an optional animated effect for your profile. Visitors can see your choices, including on private profiles.'
              .tr,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Theme'.tr,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: profileThemeChoices.map((theme) {
            final selected = _profileTheme == theme.id;
            return ChoiceChip(
              avatar: CircleAvatar(
                backgroundColor: theme.accentColor,
                radius: 8,
              ),
              label: Text(theme.label.tr),
              selected: selected,
              selectedColor: theme.accentColor,
              labelStyle: TextStyle(
                color: selected ? Colors.white : AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
              onSelected: (_) => setState(() => _profileTheme = theme.id),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        Text(
          'Effect'.tr,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: profileEffectChoices.map((effect) {
            final selected = _profileEffect == effect.id;
            return ChoiceChip(
              label: Text(effect.label.tr),
              selected: selected,
              selectedColor: AppColors.primary,
              labelStyle: TextStyle(
                color: selected ? Colors.white : AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
              onSelected: (_) => setState(() => _profileEffect = effect.id),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildVisibilityToggle(
    String label,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      title: Text(label.tr, style: const TextStyle(fontSize: 14)),
      value: value,
      activeColor: AppColors.primary,
      onChanged: onChanged,
    );
  }

  Future<void> _detectLocation() async {
    setState(() => _isDetectingLocation = true);
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          Get.snackbar('Permission Denied', 'Location permissions are denied');
          return;
        }
      }
      
      if (permission == LocationPermission.deniedForever) {
        Get.snackbar('Permission Error', 'Location permissions are permanently denied');
        return;
      }

      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high
      );
      
      _latitude = position.latitude;
      _longitude = position.longitude;

      List<Placemark> placemarks = await placemarkFromCoordinates(
        position.latitude, 
        position.longitude
      );

      if (!mounted) return;
      if (placemarks.isNotEmpty) {
        Placemark place = placemarks[0];
        String address = "${place.locality}, ${place.country}";
        setState(() {
          _locationController.text = address;
        });
      }
    } catch (e) {
      print('❌ GPS Error: $e');
      if (mounted) Get.snackbar('Error', 'Failed to get location: $e');
    } finally {
      if (mounted) setState(() => _isDetectingLocation = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() => LoadingOverlay(
      isLoading: _authController.isLoading.value,
      message: 'Updating profile...',
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios, color: AppColors.textPrimary),
            onPressed: () => Get.back(),
          ),
          title: const Text(
            'Edit Profile',
            style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
          ),
          centerTitle: true,
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Cover photo'.tr,
                    style: AppTextStyles.body2,
                  ),
                ),
                const SizedBox(height: 8),
                Obx(() {
                  final coverUrl = _authController.getFullImageUrl(
                    _authController.currentUser.value?.coverPhoto,
                  );
                  return GestureDetector(
                    onTap: _authController.pickAndUploadCoverPhoto,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        height: 150,
                        width: double.infinity,
                        decoration: const BoxDecoration(
                          gradient: AppColors.primaryGradient,
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (coverUrl != null)
                              Image.network(
                                coverUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) =>
                                    const SizedBox.shrink(),
                              ),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    Colors.black.withValues(alpha: 0.55),
                                  ],
                                ),
                              ),
                            ),
                            Positioned(
                              left: 16,
                              bottom: 14,
                              child: Text(
                                coverUrl == null
                                    ? 'Add a cover photo'.tr
                                    : 'Change cover photo'.tr,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const Positioned(
                              right: 12,
                              bottom: 10,
                              child: CircleAvatar(
                                radius: 18,
                                backgroundColor: Colors.black45,
                                child: Icon(
                                  Icons.camera_alt_outlined,
                                  color: Colors.white,
                                  size: 19,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 24),
                Center(
                  child: Stack(
                    children: [
                      Obx(() {
                        final user = _authController.currentUser.value;
                        final photoUrl = _authController.getFullImageUrl(user?.profilePhoto);
                        
                        return Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(
                            gradient: AppColors.primaryGradient,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                          ),
                          child: ClipOval(
                            child: photoUrl != null
                                ? Image.network(
                                    photoUrl,
                                    fit: BoxFit.cover,
                                    loadingBuilder: (context, child, loadingProgress) {
                                      if (loadingProgress == null) return child;
                                      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
                                    },
                                    errorBuilder: (context, error, stackTrace) => const Icon(Icons.person, size: 50, color: Colors.white),
                                  )
                                : const Icon(Icons.person, size: 50, color: Colors.white),
                          ),
                        );
                      }),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: GestureDetector(
                          onTap: () => _authController.pickAndUploadPhoto(),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                            child: const Icon(Icons.camera_alt, size: 16, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 32),

              CustomTextField(
                label: 'Full Name',
                hint: 'Enter your name',
                controller: _nameController,
                prefixIcon: Icons.person_outline,
                validator: (value) => (value == null || value.isEmpty) ? 'Name is required' : null,
              ),
              const SizedBox(height: 20),

              CustomTextField(
                label: 'Phone Number',
                hint: 'Enter your phone',
                controller: _phoneController,
                prefixIcon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 20),

              const Text('Gender', style: AppTextStyles.body2),
              const SizedBox(height: 8),
              Row(
                children: [
                  _GenderChip(label: 'Male', isSelected: _selectedGender == 'male', onTap: () => setState(() => _selectedGender = 'male')),
                  const SizedBox(width: 12),
                  _GenderChip(label: 'Female', isSelected: _selectedGender == 'female', onTap: () => setState(() => _selectedGender = 'female')),
                  const SizedBox(width: 12),
                  _GenderChip(label: 'Other', isSelected: _selectedGender == 'other', onTap: () => setState(() => _selectedGender = 'other')),
                ],
              ),
              const SizedBox(height: 20),

              const Text('Date of Birth', style: AppTextStyles.body2),
              const SizedBox(height: 8),
              InkWell(
                onTap: () => _selectDate(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border)),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today_outlined, color: AppColors.primary, size: 20),
                      const SizedBox(width: 12),
                      Text(_selectedDate == null ? 'Select your birthday' : DateFormat('MMM dd, yyyy').format(_selectedDate!), style: TextStyle(color: _selectedDate == null ? AppColors.textLight : AppColors.textPrimary)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              CustomTextField(label: 'Bio', hint: 'Write something about yourself...', controller: _bioController, prefixIcon: Icons.info_outline, maxLines: 3),
              const SizedBox(height: 20),

              // Location with GPS Button
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: CustomTextField(
                      label: 'Location',
                      hint: 'City, Country',
                      controller: _locationController,
                      prefixIcon: Icons.location_on_outlined,
                    ),
                  ),
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: _isDetectingLocation ? null : _detectLocation,
                    child: Container(
                      height: 54, width: 54,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                      ),
                      child: _isDetectingLocation
                          ? const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                          : const Icon(Icons.my_location, color: AppColors.primary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 40),

              Align(
                alignment: Alignment.centerLeft,
                child: Text('More about you'.tr, style: AppTextStyles.body2),
              ),
              const SizedBox(height: 8),
              _buildProfileDetailsEditor(),
              const SizedBox(height: 24),

              Obx(() => GradientButton(
                text: 'Save Changes',
                onPressed: _handleSave,
                isLoading: _authController.isLoading.value,
                width: double.infinity,
              )),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    )));
  }
}

class _GenderChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  const _GenderChip({required this.label, required this.isSelected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: isSelected ? AppColors.primary : AppColors.border),
          ),
          child: Text(label, textAlign: TextAlign.center, style: TextStyle(color: isSelected ? Colors.white : AppColors.textPrimary, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }
}
