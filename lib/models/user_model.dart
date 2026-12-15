class UserModel {
  final String id;
  final String? publicUserId;
  final String fullName;
  final String email;
  final String role; // Added role
  final String? phone;
  final String? gender;
  final String? dateOfBirth;
  final String? bio;
  final String? profilePhoto;
  final String? coverPhoto;
  final String? location;
  final String? latitude;
  final String? longitude;
  final bool isVerified;
  final int coins;
  final bool isActive;
  final String createdAt;
  final String? updatedAt;
  final int? activeProfileFrameId;
  final int? activePartyFrameId;
  final String? activeProfileFrameCode;
  final String? activePartyFrameCode;
  final bool isPrivateProfile;
  final bool canViewProfileDetails;
  final String? education;
  final int? heightCm;
  final String? maritalStatus;
  final String? interests;
  final bool showEducation;
  final bool showHeight;
  final bool showMaritalStatus;
  final bool showInterests;
  final String profileTheme;
  final String profileEffect;

  UserModel({
    required this.id,
    this.publicUserId,
    required this.fullName,
    required this.email,
    this.role = 'user',
    this.phone,
    this.gender,
    this.dateOfBirth,
    this.bio,
    this.profilePhoto,
    this.coverPhoto,
    this.location,
    this.latitude,
    this.longitude,
    required this.isVerified,
    this.coins = 0,
    required this.isActive,
    required this.createdAt,
    this.updatedAt,
    this.activeProfileFrameId,
    this.activePartyFrameId,
    this.activeProfileFrameCode,
    this.activePartyFrameCode,
    this.isPrivateProfile = false,
    this.canViewProfileDetails = true,
    this.education,
    this.heightCm,
    this.maritalStatus,
    this.interests,
    this.showEducation = false,
    this.showHeight = false,
    this.showMaritalStatus = false,
    this.showInterests = false,
    this.profileTheme = 'classic',
    this.profileEffect = 'none',
  });

  int? get age {
    if (dateOfBirth == null) return null;
    try {
      final dob = DateTime.parse(dateOfBirth!);
      final now = DateTime.now();
      int age = now.year - dob.year;
      if (now.month < dob.month ||
          (now.month == dob.month && now.day < dob.day)) {
        age--;
      }
      return age;
    } catch (_) {
      return null;
    }
  }

  UserModel copyWith({
    String? id,
    String? publicUserId,
    String? fullName,
    String? email,
    String? role,
    String? phone,
    String? gender,
    String? dateOfBirth,
    String? bio,
    String? profilePhoto,
    String? coverPhoto,
    String? location,
    String? latitude,
    String? longitude,
    bool? isVerified,
    int? coins,
    bool? isActive,
    String? createdAt,
    String? updatedAt,
    int? activeProfileFrameId,
    int? activePartyFrameId,
    String? activeProfileFrameCode,
    String? activePartyFrameCode,
    bool? isPrivateProfile,
    bool? canViewProfileDetails,
    String? education,
    int? heightCm,
    String? maritalStatus,
    String? interests,
    bool? showEducation,
    bool? showHeight,
    bool? showMaritalStatus,
    bool? showInterests,
    String? profileTheme,
    String? profileEffect,
  }) {
    return UserModel(
      id: id ?? this.id,
      publicUserId: publicUserId ?? this.publicUserId,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      role: role ?? this.role,
      phone: phone ?? this.phone,
      gender: gender ?? this.gender,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      bio: bio ?? this.bio,
      profilePhoto: profilePhoto ?? this.profilePhoto,
      coverPhoto: coverPhoto ?? this.coverPhoto,
      location: location ?? this.location,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      isVerified: isVerified ?? this.isVerified,
      coins: coins ?? this.coins,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      activeProfileFrameId: activeProfileFrameId ?? this.activeProfileFrameId,
      activePartyFrameId: activePartyFrameId ?? this.activePartyFrameId,
      activeProfileFrameCode:
          activeProfileFrameCode ?? this.activeProfileFrameCode,
      activePartyFrameCode: activePartyFrameCode ?? this.activePartyFrameCode,
      isPrivateProfile: isPrivateProfile ?? this.isPrivateProfile,
      canViewProfileDetails:
          canViewProfileDetails ?? this.canViewProfileDetails,
      education: education ?? this.education,
      heightCm: heightCm ?? this.heightCm,
      maritalStatus: maritalStatus ?? this.maritalStatus,
      interests: interests ?? this.interests,
      showEducation: showEducation ?? this.showEducation,
      showHeight: showHeight ?? this.showHeight,
      showMaritalStatus: showMaritalStatus ?? this.showMaritalStatus,
      showInterests: showInterests ?? this.showInterests,
      profileTheme: profileTheme ?? this.profileTheme,
      profileEffect: profileEffect ?? this.profileEffect,
    );
  }

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'].toString(),
      publicUserId: json['public_user_id']?.toString(),
      fullName: json['full_name'] ?? '',
      email: json['email'] ?? '',
      role: json['role'] ?? 'user',
      phone: json['phone'],
      gender: json['gender'],
      dateOfBirth: json['date_of_birth'],
      bio: json['bio'],
      profilePhoto: json['profile_photo'],
      coverPhoto: json['cover_photo']?.toString(),
      location: json['location'],
      latitude: json['latitude'],
      longitude: json['longitude'],
      isVerified:
          json['is_verified'] == '1' ||
          json['is_verified'] == 1 ||
          json['is_verified'] == true,
      coins: int.tryParse(json['coins'].toString()) ?? 0,
      isActive:
          json['is_active'] == '1' ||
          json['is_active'] == 1 ||
          json['is_active'] == true,
      createdAt: json['created_at'] ?? '',
      updatedAt: json['updated_at'],
      activeProfileFrameId: json['active_profile_frame_id'] != null
          ? int.tryParse(json['active_profile_frame_id'].toString())
          : null,
      activePartyFrameId: json['active_party_frame_id'] != null
          ? int.tryParse(json['active_party_frame_id'].toString())
          : null,
      activeProfileFrameCode: json['active_profile_frame_code']?.toString(),
      activePartyFrameCode: json['active_party_frame_code']?.toString(),
      isPrivateProfile:
          json['is_private_profile'] == true ||
          json['is_private_profile'] == 1 ||
          json['is_private_profile'] == '1' ||
          json['is_private_profile'] == 'true',
      canViewProfileDetails:
          json['can_view_profile_details'] == null ||
          json['can_view_profile_details'] == true ||
          json['can_view_profile_details'] == 1 ||
          json['can_view_profile_details'] == '1',
      education: json['education']?.toString(),
      heightCm: int.tryParse(json['height_cm']?.toString() ?? ''),
      maritalStatus: json['marital_status']?.toString(),
      interests: json['interests']?.toString(),
      showEducation: _parseBool(json['show_education']),
      showHeight: _parseBool(json['show_height']),
      showMaritalStatus: _parseBool(json['show_marital_status']),
      showInterests: _parseBool(json['show_interests']),
      profileTheme: json['profile_theme']?.toString() ?? 'classic',
      profileEffect: json['profile_effect']?.toString() ?? 'none',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'public_user_id': publicUserId,
      'full_name': fullName,
      'email': email,
      'role': role,
      'phone': phone,
      'gender': gender,
      'date_of_birth': dateOfBirth,
      'bio': bio,
      'profile_photo': profilePhoto,
      'cover_photo': coverPhoto,
      'location': location,
      'latitude': latitude,
      'longitude': longitude,
      'is_verified': isVerified,
      'coins': coins,
      'is_active': isActive,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'active_profile_frame_id': activeProfileFrameId,
      'active_party_frame_id': activePartyFrameId,
      'active_profile_frame_code': activeProfileFrameCode,
      'active_party_frame_code': activePartyFrameCode,
      'is_private_profile': isPrivateProfile,
      'can_view_profile_details': canViewProfileDetails,
      'education': education,
      'height_cm': heightCm,
      'marital_status': maritalStatus,
      'interests': interests,
      'show_education': showEducation,
      'show_height': showHeight,
      'show_marital_status': showMaritalStatus,
      'show_interests': showInterests,
      'profile_theme': profileTheme,
      'profile_effect': profileEffect,
    };
  }
}

bool _parseBool(dynamic value) =>
    value == true || value == 1 || value == '1' || value == 'true';
