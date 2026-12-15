import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppLocale {
  static const preferenceKey = 'app_language_code';
  static const supportedLocales = [
    Locale('en', 'US'),
    Locale('vi', 'VN'),
    Locale('zh', 'CN'),
    Locale('fr', 'FR'),
  ];

  static Locale fromCode(String code) {
    return switch (code) {
      'vi' => const Locale('vi', 'VN'),
      'zh' => const Locale('zh', 'CN'),
      'fr' => const Locale('fr', 'FR'),
      _ => const Locale('en', 'US'),
    };
  }

  static String codeFromLocale(Locale? locale) {
    final code = locale?.languageCode ?? 'en';
    return const {'en', 'vi', 'zh', 'fr'}.contains(code) ? code : 'en';
  }

  static Future<Locale> loadSaved() async {
    final preferences = await SharedPreferences.getInstance();
    return fromCode(preferences.getString(preferenceKey) ?? 'en');
  }

  static Future<void> save(String code) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(preferenceKey, code);
  }
}

class AppTranslations extends Translations {
  static const _english = {
    'Discover': 'Discover',
    'Matches': 'Matches',
    'Party': 'Party',
    'Messages': 'Messages',
    'Profile': 'Profile',
    'Send a GIF': 'Send a GIF',
    'Choose GIF from device': 'Choose GIF from device',
    'GIF too large': 'GIF too large',
    'Unsupported keyboard sticker': 'Unsupported keyboard sticker',
    'This keyboard sticker format is not supported.':
        'This keyboard sticker format is not supported.',
    'Unable to read keyboard sticker': 'Unable to read keyboard sticker',
    'The keyboard did not provide image data.':
        'The keyboard did not provide image data.',
    'Keyboard sticker too large': 'Keyboard sticker too large',
    'Sticker images must be 5 MB or smaller.':
        'Sticker images must be 5 MB or smaller.',
    'Unable to send keyboard sticker': 'Unable to send keyboard sticker',
    'Please try a smaller sticker or use the Vamper sticker picker.':
        'Please try a smaller sticker or use the Vamper sticker picker.',
    'GIF files must be 10 MB or smaller.':
        'GIF files must be 10 MB or smaller.',
    'Choose a GIF that is 10 MB or smaller.':
        'Choose a GIF that is 10 MB or smaller.',
    'The selected GIF could not be read.':
        'The selected GIF could not be read.',
    'Unable to send GIF': 'Unable to send GIF',
    'Unable to send sticker': 'Unable to send sticker',
    'Emojis (😊)': 'Emojis (😊)',
    'Vamper Exclusive (💎)': 'Vamper Exclusive (💎)',
    'Love': 'Love',
    'Adore': 'Adore',
    'Hug': 'Hug',
    'Kiss': 'Kiss',
    'Rose': 'Rose',
    'Celebrate': 'Celebrate',
    'Sparkle': 'Sparkle',
    'Unicorn': 'Unicorn',
    'Crown': 'Crown',
    'Fire': 'Fire',
    'Teddy bear': 'Teddy bear',
    'Laugh': 'Laugh',
    'Wow': 'Wow',
    'Great': 'Great',
    'Please': 'Please',
    'Cool': 'Cool',
    'Sleepy': 'Sleepy',
    'Cat love': 'Cat love',
    'My profile QR code': 'My profile QR code',
    'Clear': 'Clear',
    'Search people, posts, email or 7-digit ID...':
        'Search people, posts, email or 7-digit ID...',
    'Search for people by name, email, or seven-digit ID.':
        'Search for people by name, email, or seven-digit ID.',
    'More about you': 'More about you',
    'Each detail is optional. Public-profile visitors only see fields you enable; private-profile settings still apply.':
        'Each detail is optional. Public-profile visitors only see fields you enable; private-profile settings still apply.',
    'More about me': 'More about me',
    'Could not load profile details. Retry before editing them.':
        'Could not load profile details. Retry before editing them.',
    'Education': 'Education',
    'School, degree, or field of study': 'School, degree, or field of study',
    'Education must be 160 characters or fewer.':
        'Education must be 160 characters or fewer.',
    'Height (cm)': 'Height (cm)',
    'For example, 170': 'For example, 170',
    'Height': 'Height',
    'Enter a height from 100 to 250 cm.': 'Enter a height from 100 to 250 cm.',
    'Marital status': 'Marital status',
    'Single': 'Single',
    'In a relationship': 'In a relationship',
    'Married': 'Married',
    'Divorced': 'Divorced',
    'Widowed': 'Widowed',
    'Other': 'Other',
    'Show education publicly': 'Show education publicly',
    'Show height publicly': 'Show height publicly',
    'Show marital status publicly': 'Show marital status publicly',
    'Interests': 'Interests',
    'Separate interests with commas': 'Separate interests with commas',
    'Interests must be 500 characters or fewer.':
        'Interests must be 500 characters or fewer.',
    'Show interests publicly': 'Show interests publicly',
    'Share QR code': 'Share QR code',
    'Unable to share QR code': 'Unable to share QR code',
    'Scan profile QR code': 'Scan profile QR code',
    'Scan this code to open the profile in Vamper.':
        'Scan this code to open the profile in Vamper.',
    'Place the profile QR code inside the frame.':
        'Place the profile QR code inside the frame.',
    'Camera access is required to scan QR codes.':
        'Camera access is required to scan QR codes.',
    'Profile link copied': 'Profile link copied',
    'Copy link': 'Copy link',
    'Copied': 'Copied',
    'Share': 'Share',
    'My Vamper profile': 'My Vamper profile',
    'Unable to share profile link': 'Unable to share profile link',
    'No moments shared yet.': 'No moments shared yet.',
    'Be the first to share a moment!': 'Be the first to share a moment!',
    'Find Your Match': 'Find Your Match',
    'Random Interactions': 'Random Interactions',
    'Soul Match': 'Soul Match',
    'Voice Match': 'Voice Match',
    'Lover Card': 'Lover Card',
    'Daily Discovery': 'Daily Discovery',
    'Start Swiping': 'Start Swiping',
    'Find people near you right now': 'Find people near you right now',
    'Your Matches': 'Your Matches',
    'Match with someone to start chatting!':
        'Match with someone to start chatting!',
    'Verified': 'Verified',
    'Vamper member': 'Vamper member',
    'View profile': 'View profile',
    'Edit profile': 'Edit profile',
    'Gift Collection': 'Gift Collection',
    'Gifts you have received': 'Gifts you have received',
    'Item Store': 'Item Store',
    'Avatars and profile frames': 'Avatars and profile frames',
    'Settings': 'Settings',
    'Privacy and app preferences': 'Privacy and app preferences',
    'Help & Support': 'Help & Support',
    'Get help with your account': 'Get help with your account',
    'Log out': 'Log out',
    'Sign out of this account': 'Sign out of this account',
    'Log out?': 'Log out?',
    'You can sign back in at any time.':
        'You can sign back in at any time.',
    'Cancel': 'Cancel',
    'Verify': 'Verify',
    'Language': 'Language',
    'Choose language': 'Choose language',
    'Apply language?': 'Apply language?',
    'The selected language will be applied immediately to supported screens.':
        'The selected language will be applied immediately to supported screens.',
    'Apply': 'Apply',
    'Language updated': 'Language updated',
    'English': 'English',
    'Vietnamese': 'Vietnamese',
    'Simplified Chinese': 'Simplified Chinese',
    'French': 'French',
    'Account': 'Account',
    'Privacy': 'Privacy',
    'Notifications': 'Notifications',
    'Security': 'Security',
    'App': 'App',
    'Dark mode': 'Dark mode',
    'Use dark theme for low-light browsing':
        'Use dark theme for low-light browsing',
    'Clear cache': 'Clear cache',
    'Clear image cache': 'Clear image cache',
    'Free temporary in-memory image data': 'Free temporary in-memory image data',
    'Image cache cleared': 'Image cache cleared',
    'Temporary in-memory image data was cleared. Your settings and sign-in were kept.':
        'Temporary in-memory image data was cleared. Your settings and sign-in were kept.',
    'Could not load settings': 'Could not load settings',
    'Could not save setting': 'Could not save setting',
    'Could not load security status': 'Could not load security status',
    'Security update failed': 'Security update failed',
    'Could not sign out device': 'Could not sign out device',
    'Could not sign out devices': 'Could not sign out devices',
    'Sessions updated': 'Sessions updated',
    'Other sessions signed out.': 'Other sessions signed out.',
    'Remove temporary app data': 'Remove temporary app data',
    'Name, bio, interests, photo': 'Name, bio, interests, photo',
    'Change password': 'Change password',
    'Update your login password': 'Update your login password',
    'Blocked users': 'Blocked users',
    'Manage your block list': 'Manage your block list',
    'Private profile': 'Private profile',
    'Cover photo': 'Cover photo',
    'Add a cover photo': 'Add a cover photo',
    'Change cover photo': 'Change cover photo',
    'Cover photo updated!': 'Cover photo updated!',
    'The server did not confirm saving the cover photo. Update the profile API, then try again.':
        'The server did not confirm saving the cover photo. Update the profile API, then try again.',
    'Only mutual followers can see profile details and posts.':
        'Only mutual followers can see profile details and posts.',
    'Profile Unavailable': 'Profile Unavailable',
    'This profile is unavailable because one account has blocked the other.':
        'This profile is unavailable because one account has blocked the other.',
    'Unable to load this profile. Please try again.':
        'Unable to load this profile. Please try again.',
    'Only approved people can view your profile':
        'Only approved people can view your profile',
    'Only mutual followers can view your profile':
        'Only people who follow each other can view this profile',
    'Show online status': 'Show online status',
    'Let others see when you are active': 'Let others see when you are active',
    'Show in search results': 'Show in search results',
    'Allow others to discover your profile':
        'Allow others to discover your profile',
    'Allow direct messages': 'Allow direct messages',
    'Let users message you without match': 'Let users message you without match',
    'Push notifications': 'Push notifications',
    'In-app notifications': 'In-app notifications',
    'Alerts appear while the app is open': 'Alerts appear while the app is open',
    'Alerts for likes, messages and party updates':
        'Alerts for likes, messages and party updates',
    'Follower alerts': 'Follower alerts',
    'When someone follows your profile': 'When someone follows your profile',
    'Party alerts': 'Party alerts',
    'Gifts and updates from Party rooms': 'Gifts and updates from Party rooms',
    'Two-factor authentication': 'Two-factor authentication',
    'Authenticator verification': 'Authenticator verification',
    'Authenticator verification failed': 'Authenticator verification failed',
    'Authenticator code': 'Authenticator code',
    'Enter the six-digit code from your authenticator app.':
        'Enter the six-digit code from your authenticator app.',
    'The sign-in challenge is invalid.': 'The sign-in challenge is invalid.',
    'Checking status': 'Checking status',
    'Enabled': 'Enabled',
    'Disabled': 'Disabled',
    'Set up authenticator app': 'Set up authenticator app',
    'Add this key to your authenticator app:':
        'Add this key to your authenticator app:',
    'Enter the current six-digit authenticator code.':
        'Enter the current six-digit authenticator code.',
    'Turn off two-factor authentication': 'Turn off two-factor authentication',
    'Security updated': 'Security updated',
    'Two-factor authentication enabled.': 'Two-factor authentication enabled.',
    'Two-factor authentication disabled.': 'Two-factor authentication disabled.',
    'Add an extra layer of security': 'Add an extra layer of security',
    'This feature will be enabled in the next security update.':
        'This feature will be enabled in the next security update.',
    'Active sessions': 'Active sessions',
    'This device': 'This device',
    'Signed-in device': 'Signed-in device',
    'Unknown device': 'Unknown device',
    'Device': 'Device',
    'Current': 'Current',
    'No active sessions': 'No active sessions',
    'Sign out this device?': 'Sign out this device?',
    'This device will need to sign in again.':
        'This device will need to sign in again.',
    'Sign out': 'Sign out',
    'Sign out other devices': 'Sign out other devices',
    'Sign out other devices?': 'Sign out other devices?',
    'Sign out others': 'Sign out others',
    'This keeps the current device signed in.':
        'This keeps the current device signed in.',
    'Try again': 'Try again',
    'Review devices logged into your account':
        'Review devices logged into your account',
    'Manage devices logged into your account':
        'Manage devices logged into your account',
    'You can review and disconnect devices from a future update.':
        'You can review and disconnect devices from a future update.',
    'Current password': 'Current password',
    'New password': 'New password',
    'Confirm password': 'Confirm password',
    'Save': 'Save',
    'Missing information': 'Missing information',
    'Please complete all password fields.':
        'Please complete all password fields.',
    'Password mismatch': 'Password mismatch',
    'New password and confirm password must match.':
        'New password and confirm password must match.',
    'Password updated': 'Password updated',
    'Password has been changed.': 'Password has been changed.',
    'Password update failed': 'Password update failed',
    'Privacy settings': 'Privacy settings',
    'Online status': 'Online status',
    'Direct messages': 'Direct messages',
    'Allow users to message you directly': 'Allow users to message you directly',
    'Review and remove people on your block list':
        'Review and remove people on your block list',
    'OK': 'OK',
    'Could not update language': 'Could not update language',
    'Cache cleared': 'Cache cleared',
    'Temporary local settings have been reset without affecting your login session.':
        'Temporary local settings have been reset without affecting your login session.',
    'Support': 'Support',
    'Help center': 'Help center',
    'Guides and troubleshooting': 'Guides and troubleshooting',
    'Support articles will be added soon.': 'Support articles will be added soon.',
    'Send feedback': 'Send feedback',
    'Share ideas or report issues': 'Share ideas or report issues',
    'Feedback form will be available in the next release.':
        'Feedback form will be available in the next release.',
    'The selected audio file could not be read.':
        'The selected audio file could not be read.',
    'Choose an audio file up to 10 GB.':
        'Choose an audio file up to 10 GB.',
    'Cancel upload': 'Cancel upload',
    'The music upload response was incomplete.':
        'The music upload response was incomplete.',
    'Unable to play Party music': 'Unable to play Party music',
    'Unable to play Party video': 'Unable to play Party video',
    'The video platform could not play this link. Check that it is public and embeddable.':
        'The video platform could not play this link. Check that it is public and embeddable.',
    'Unsupported video link': 'Unsupported video link',
    'Paste a public YouTube video or canonical TikTok video link.':
        'Paste a public YouTube video or canonical TikTok video link.',
    'Play a video link': 'Play a video link',
    'Paste a YouTube or TikTok video URL': 'Paste a YouTube or TikTok video URL',
    'Video uses the official platform player. Each device may need a tap to start playback.':
        'Video uses the official platform player. Each device may need a tap to start playback.',
    'Add a music link': 'Add a music link',
    'Paste a Spotify, YouTube, or TikTok link':
        'Paste a Spotify, YouTube, or TikTok link',
    'Paste a Spotify, YouTube, or TikTok link.':
        'Paste a Spotify, YouTube, or TikTok link.',
    'Links use official provider players. Each device may need a tap to start playback.':
        'Links use official provider players. Each device may need a tap to start playback.',
    'Unsupported music link': 'Unsupported music link',
    'Unable to play linked media': 'Unable to play linked media',
    'YouTube player error code: @code': 'YouTube player error code: @code',
    'Spotify could not load this link. Check that it is available and embeddable.':
        'Spotify could not load this link. Check that it is available and embeddable.',
    'Tap to hear Party music': 'Tap to hear Party music',
    'Unable to stop music': 'Unable to stop music',
    'Could not notify everyone in the Party that music stopped.':
        'Could not notify everyone in the Party that music stopped.',
    'Unable to play music': 'Unable to play music',
    'Unable to control music': 'Unable to control music',
    'Music stopped locally': 'Music stopped locally',
    'The Party could not be notified that playback stopped.':
        'The Party could not be notified that playback stopped.',
    'Music paused locally': 'Music paused locally',
    'The Party could not be notified that playback paused.':
        'The Party could not be notified that playback paused.',
    'Now playing': 'Now playing',
    'Music paused': 'Music paused',
    'Continue': 'Continue',
    'Choosing…': 'Choosing…',
    'Play Music': 'Play Music',
    'Video link': 'Video link',
    'Music link': 'Music link',
    'Pause': 'Pause',
    'Resume': 'Resume',
    'Stop Music': 'Stop Music',
    'How can we help?': 'How can we help?',
    'Find answers or contact our support team.':
        'Find answers or contact our support team.',
    'Search help articles': 'Search help articles',
    'Frequently asked questions': 'Frequently asked questions',
    'No help articles match your search.':
        'No help articles match your search.',
    'Still need help?': 'Still need help?',
    'Contact our support team by email.':
        'Contact our support team by email.',
    'Contact support': 'Contact support',
    'Could not open email': 'Could not open email',
    'Please email us at @email': 'Please email us at @email',
    'Vamper support request': 'Vamper support request',
    'Please describe the issue, what you expected to happen, and the steps to reproduce it.\n\nIf this is about a payment, include the order number. Do not include your password or full card details.':
        'Please describe the issue, what you expected to happen, and the steps to reproduce it.\n\nIf this is about a payment, include the order number. Do not include your password or full card details.',
    'I cannot sign in to my account': 'I cannot sign in to my account',
    'Check that your email and password are correct. If you forgot your password, use the password reset option on the sign-in screen. Contact support if you still cannot access your account.':
        'Check that your email and password are correct. If you forgot your password, use the password reset option on the sign-in screen. Contact support if you still cannot access your account.',
    'How do I change my language?': 'How do I change my language?',
    'Open Profile, tap Settings, then choose Language under App. Your selection is saved and applied to supported screens.':
        'Open Profile, tap Settings, then choose Language under App. Your selection is saved and applied to supported screens.',
    'Where can I see or buy VPC coins?': 'Where can I see or buy VPC coins?',
    'Your coin balance appears at the top of Profile. Open the coin shop to view available packages and payment methods. If a completed payment does not appear, contact support with your order details before trying to pay again.':
        'Your coin balance appears at the top of Profile. Open the coin shop to view available packages and payment methods. If a completed payment does not appear, contact support with your order details before trying to pay again.',
    'How do I send a gift in a Party?': 'How do I send a gift in a Party?',
    'Open the Party room and choose a participant or tap Gift Host. Select a gift and confirm the purchase using your available VPC coins.':
        'Open the Party room and choose a participant or tap Gift Host. Select a gift and confirm the purchase using your available VPC coins.',
    'How can I manage privacy and blocked users?':
        'How can I manage privacy and blocked users?',
    'Open Profile, then Settings. Privacy options and your blocked users list are available there.':
        'Open Profile, then Settings. Privacy options and your blocked users list are available there.',
    'How do I report a problem or give feedback?':
        'How do I report a problem or give feedback?',
    'Use Contact support below to email us. Include what happened, the steps to reproduce it, and any relevant order number. Do not include your password or payment card details.':
        'Use Contact support below to email us. Include what happened, the steps to reproduce it, and any relevant order number. Do not include your password or payment card details.',
    'Can I play music in a Party?': 'Can I play music in a Party?',
    'Party music sharing is currently available to the host on Android. It uses screen sharing, so review the confirmation before starting and share only audio you have permission to use.':
        'Party music sharing is currently available to the host on Android. It uses screen sharing, so review the confirmation before starting and share only audio you have permission to use.',
  };

  static const _vietnamese = {
    'Discover': 'Khám phá',
    'Matches': 'Kết đôi',
    'Party': 'Phòng tiệc',
    'Messages': 'Tin nhắn',
    'Profile': 'Hồ sơ',
    'Send a GIF': 'Gửi ảnh GIF',
    'Choose GIF from device': 'Chọn ảnh GIF từ thiết bị',
    'GIF too large': 'GIF quá lớn',
    'Unsupported keyboard sticker': 'Nhãn dán bàn phím không được hỗ trợ',
    'This keyboard sticker format is not supported.':
        'Định dạng nhãn dán từ bàn phím này chưa được hỗ trợ.',
    'Unable to read keyboard sticker': 'Không thể đọc nhãn dán từ bàn phím',
    'The keyboard did not provide image data.':
        'Bàn phím không cung cấp dữ liệu hình ảnh.',
    'Keyboard sticker too large': 'Nhãn dán từ bàn phím quá lớn',
    'Sticker images must be 5 MB or smaller.':
        'Ảnh nhãn dán phải có dung lượng tối đa 5 MB.',
    'Unable to send keyboard sticker': 'Không thể gửi nhãn dán từ bàn phím',
    'Please try a smaller sticker or use the Vamper sticker picker.':
        'Hãy thử nhãn dán nhỏ hơn hoặc dùng bộ chọn nhãn dán Vamper.',
    'GIF files must be 10 MB or smaller.':
        'Tệp GIF phải có dung lượng tối đa 10 MB.',
    'Choose a GIF that is 10 MB or smaller.':
        'Hãy chọn ảnh GIF có dung lượng tối đa 10 MB.',
    'The selected GIF could not be read.':
        'Không thể đọc tệp GIF đã chọn.',
    'Unable to send GIF': 'Không thể gửi GIF',
    'Unable to send sticker': 'Không thể gửi nhãn dán',
    'Emojis (😊)': 'Biểu tượng cảm xúc (😊)',
    'Vamper Exclusive (💎)': 'Nhãn dán độc quyền Vamper (💎)',
    'Love': 'Yêu thương',
    'Adore': 'Say mê',
    'Hug': 'Ôm',
    'Kiss': 'Nụ hôn',
    'Rose': 'Hoa hồng',
    'Celebrate': 'Ăn mừng',
    'Sparkle': 'Lấp lánh',
    'Unicorn': 'Kỳ lân',
    'Crown': 'Vương miện',
    'Fire': 'Bùng cháy',
    'Teddy bear': 'Gấu bông',
    'Laugh': 'Cười',
    'Wow': 'Ồ',
    'Great': 'Tuyệt vời',
    'Please': 'Làm ơn',
    'Cool': 'Ngầu',
    'Sleepy': 'Buồn ngủ',
    'Cat love': 'Mèo yêu',
    'My profile QR code': 'Mã QR hồ sơ của tôi',
    'Clear': 'Xóa',
    'Search people, posts, email or 7-digit ID...':
        'Tìm người, bài viết, email hoặc ID 7 chữ số...',
    'Search for people by name, email, or seven-digit ID.':
        'Tìm người bằng tên, email hoặc ID gồm bảy chữ số.',
    'More about you': 'Thông tin thêm về bạn',
    'Each detail is optional. Public-profile visitors only see fields you enable; private-profile settings still apply.':
        'Mỗi mục đều không bắt buộc. Người xem hồ sơ công khai chỉ thấy các mục bạn bật; quyền riêng tư của hồ sơ riêng tư vẫn được áp dụng.',
    'More about me': 'Thông tin thêm về tôi',
    'Could not load profile details. Retry before editing them.':
        'Không thể tải thông tin hồ sơ. Hãy thử lại trước khi chỉnh sửa.',
    'Education': 'Học vấn',
    'School, degree, or field of study': 'Trường học, bằng cấp hoặc ngành học',
    'Education must be 160 characters or fewer.':
        'Học vấn không được vượt quá 160 ký tự.',
    'Height (cm)': 'Chiều cao (cm)',
    'For example, 170': 'Ví dụ: 170',
    'Height': 'Chiều cao',
    'Enter a height from 100 to 250 cm.':
        'Nhập chiều cao từ 100 đến 250 cm.',
    'Marital status': 'Tình trạng hôn nhân',
    'Single': 'Độc thân',
    'In a relationship': 'Đang trong một mối quan hệ',
    'Married': 'Đã kết hôn',
    'Divorced': 'Đã ly hôn',
    'Widowed': 'Góa',
    'Other': 'Khác',
    'Show education publicly': 'Công khai học vấn',
    'Show height publicly': 'Công khai chiều cao',
    'Show marital status publicly': 'Công khai tình trạng hôn nhân',
    'Interests': 'Sở thích',
    'Separate interests with commas': 'Phân cách các sở thích bằng dấu phẩy',
    'Interests must be 500 characters or fewer.':
        'Sở thích không được vượt quá 500 ký tự.',
    'Show interests publicly': 'Công khai sở thích',
    'Share QR code': 'Chia sẻ mã QR',
    'Unable to share QR code': 'Không thể chia sẻ mã QR',
    'Scan profile QR code': 'Quét mã QR hồ sơ',
    'Scan this code to open the profile in Vamper.':
        'Quét mã này để mở hồ sơ trong Vamper.',
    'Place the profile QR code inside the frame.':
        'Đưa mã QR hồ sơ vào trong khung.',
    'Camera access is required to scan QR codes.':
        'Cần quyền truy cập camera để quét mã QR.',
    'Profile link copied': 'Đã sao chép liên kết hồ sơ',
    'Copy link': 'Sao chép liên kết',
    'Copied': 'Đã sao chép',
    'Share': 'Chia sẻ',
    'My Vamper profile': 'Hồ sơ Vamper của tôi',
    'Unable to share profile link': 'Không thể chia sẻ liên kết hồ sơ',
    'No moments shared yet.': 'Chưa có bài viết nào.',
    'Be the first to share a moment!': 'Hãy là người đầu tiên chia sẻ nhé!',
    'Find Your Match': 'Tìm người phù hợp',
    'Random Interactions': 'Kết nối ngẫu nhiên',
    'Soul Match': 'Kết nối tâm hồn',
    'Voice Match': 'Kết nối bằng giọng nói',
    'Lover Card': 'Thẻ tình yêu',
    'Daily Discovery': 'Khám phá mỗi ngày',
    'Start Swiping': 'Bắt đầu khám phá',
    'Find people near you right now': 'Tìm những người ở gần bạn ngay bây giờ',
    'Your Matches': 'Người đã kết đôi',
    'Match with someone to start chatting!':
        'Hãy kết đôi với ai đó để bắt đầu trò chuyện!',
    'Verified': 'Đã xác minh',
    'Vamper member': 'Thành viên Vamper',
    'View profile': 'Xem hồ sơ',
    'Edit profile': 'Chỉnh sửa hồ sơ',
    'Gift Collection': 'Bộ sưu tập quà',
    'Gifts you have received': 'Những món quà bạn đã nhận',
    'Item Store': 'Cửa hàng vật phẩm',
    'Avatars and profile frames': 'Ảnh đại diện và khung hồ sơ',
    'Settings': 'Cài đặt',
    'Privacy and app preferences': 'Quyền riêng tư và tùy chọn ứng dụng',
    'Help & Support': 'Trợ giúp và hỗ trợ',
    'Get help with your account': 'Nhận trợ giúp về tài khoản',
    'Log out': 'Đăng xuất',
    'Sign out of this account': 'Thoát khỏi tài khoản này',
    'Log out?': 'Đăng xuất?',
    'You can sign back in at any time.':
        'Bạn có thể đăng nhập lại bất cứ lúc nào.',
    'Cancel': 'Hủy',
    'Verify': 'Xác minh',
    'Language': 'Ngôn ngữ',
    'Choose language': 'Chọn ngôn ngữ',
    'Apply language?': 'Áp dụng ngôn ngữ?',
    'The selected language will be applied immediately to supported screens.':
        'Ngôn ngữ đã chọn sẽ được áp dụng ngay cho các màn hình được hỗ trợ.',
    'Apply': 'Áp dụng',
    'Language updated': 'Đã cập nhật ngôn ngữ',
    'English': 'Tiếng Anh',
    'Vietnamese': 'Tiếng Việt',
    'Simplified Chinese': 'Tiếng Trung giản thể',
    'French': 'Tiếng Pháp',
    'Account': 'Tài khoản',
    'Privacy': 'Quyền riêng tư',
    'Notifications': 'Thông báo',
    'Security': 'Bảo mật',
    'App': 'Ứng dụng',
    'Dark mode': 'Chế độ tối',
    'Use dark theme for low-light browsing':
        'Dùng giao diện tối khi sử dụng trong điều kiện thiếu sáng',
    'Clear cache': 'Xóa bộ nhớ đệm',
    'Clear image cache': 'Xóa bộ nhớ đệm hình ảnh',
    'Free temporary in-memory image data': 'Giải phóng dữ liệu hình ảnh tạm thời trong bộ nhớ',
    'Image cache cleared': 'Đã xóa bộ nhớ đệm hình ảnh',
    'Temporary in-memory image data was cleared. Your settings and sign-in were kept.':
        'Đã xóa dữ liệu hình ảnh tạm thời trong bộ nhớ. Cài đặt và phiên đăng nhập vẫn được giữ.',
    'Could not load settings': 'Không thể tải cài đặt',
    'Could not save setting': 'Không thể lưu cài đặt',
    'Could not load security status': 'Không thể tải trạng thái bảo mật',
    'Security update failed': 'Cập nhật bảo mật thất bại',
    'Could not sign out device': 'Không thể đăng xuất thiết bị',
    'Could not sign out devices': 'Không thể đăng xuất các thiết bị',
    'Sessions updated': 'Đã cập nhật phiên đăng nhập',
    'Other sessions signed out.': 'Đã đăng xuất các phiên khác.',
    'Remove temporary app data': 'Xóa dữ liệu tạm thời của ứng dụng',
    'Name, bio, interests, photo': 'Tên, tiểu sử, sở thích, ảnh',
    'Change password': 'Đổi mật khẩu',
    'Update your login password': 'Cập nhật mật khẩu đăng nhập',
    'Blocked users': 'Người dùng đã chặn',
    'Manage your block list': 'Quản lý danh sách chặn',
    'Private profile': 'Hồ sơ riêng tư',
    'Cover photo': 'Ảnh bìa',
    'Add a cover photo': 'Thêm ảnh bìa',
    'Change cover photo': 'Đổi ảnh bìa',
    'Cover photo updated!': 'Đã cập nhật ảnh bìa!',
    'The server did not confirm saving the cover photo. Update the profile API, then try again.':
        'Máy chủ chưa xác nhận đã lưu ảnh bìa. Hãy cập nhật API hồ sơ rồi thử lại.',
    'Only mutual followers can see profile details and posts.':
        'Chỉ những người theo dõi lẫn nhau mới xem được thông tin hồ sơ và bài đăng.',
    'Profile Unavailable': 'Không thể xem hồ sơ',
    'This profile is unavailable because one account has blocked the other.':
        'Không thể xem hồ sơ này vì một trong hai tài khoản đã chặn tài khoản còn lại.',
    'Unable to load this profile. Please try again.':
        'Không thể tải hồ sơ này. Vui lòng thử lại.',
    'Only approved people can view your profile':
        'Chỉ người được chấp thuận mới xem được hồ sơ của bạn',
    'Only mutual followers can view your profile':
        'Chỉ những người theo dõi lẫn nhau mới xem được hồ sơ này',
    'Show online status': 'Hiển thị trạng thái trực tuyến',
    'Let others see when you are active': 'Cho người khác biết khi bạn đang hoạt động',
    'Show in search results': 'Hiển thị trong kết quả tìm kiếm',
    'Allow others to discover your profile': 'Cho phép người khác tìm thấy hồ sơ của bạn',
    'Allow direct messages': 'Cho phép tin nhắn trực tiếp',
    'Let users message you without match': 'Cho phép nhắn tin dù chưa kết đôi',
    'Push notifications': 'Thông báo đẩy',
    'In-app notifications': 'Thông báo trong ứng dụng',
    'Alerts appear while the app is open': 'Cảnh báo chỉ xuất hiện khi ứng dụng đang mở',
    'Alerts for likes, messages and party updates':
        'Thông báo về lượt thích, tin nhắn và cập nhật phòng tiệc',
    'Follower alerts': 'Thông báo người theo dõi',
    'When someone follows your profile': 'Khi có người theo dõi hồ sơ của bạn',
    'Party alerts': 'Thông báo Party',
    'Gifts and updates from Party rooms': 'Quà tặng và cập nhật từ phòng Party',
    'Two-factor authentication': 'Xác thực hai yếu tố',
    'Authenticator verification': 'Xác minh bằng ứng dụng xác thực',
    'Authenticator verification failed': 'Xác minh ứng dụng xác thực thất bại',
    'Authenticator code': 'Mã xác thực',
    'Enter the six-digit code from your authenticator app.':
        'Nhập mã gồm sáu chữ số từ ứng dụng xác thực.',
    'The sign-in challenge is invalid.': 'Yêu cầu đăng nhập không hợp lệ.',
    'Checking status': 'Đang kiểm tra trạng thái',
    'Enabled': 'Đã bật',
    'Disabled': 'Đã tắt',
    'Set up authenticator app': 'Thiết lập ứng dụng xác thực',
    'Add this key to your authenticator app:':
        'Thêm khóa này vào ứng dụng xác thực:',
    'Enter the current six-digit authenticator code.':
        'Nhập mã xác thực sáu chữ số hiện tại.',
    'Turn off two-factor authentication': 'Tắt xác thực hai yếu tố',
    'Security updated': 'Đã cập nhật bảo mật',
    'Two-factor authentication enabled.': 'Đã bật xác thực hai yếu tố.',
    'Two-factor authentication disabled.': 'Đã tắt xác thực hai yếu tố.',
    'Add an extra layer of security': 'Tăng thêm một lớp bảo mật',
    'This feature will be enabled in the next security update.':
        'Tính năng này sẽ được bật trong bản cập nhật bảo mật tiếp theo.',
    'Active sessions': 'Phiên đăng nhập đang hoạt động',
    'This device': 'Thiết bị này',
    'Signed-in device': 'Thiết bị đã đăng nhập',
    'Unknown device': 'Thiết bị không xác định',
    'Device': 'Thiết bị',
    'Current': 'Hiện tại',
    'No active sessions': 'Không có phiên đăng nhập đang hoạt động',
    'Sign out this device?': 'Đăng xuất thiết bị này?',
    'This device will need to sign in again.':
        'Thiết bị này sẽ cần đăng nhập lại.',
    'Sign out': 'Đăng xuất',
    'Sign out other devices': 'Đăng xuất thiết bị khác',
    'Sign out other devices?': 'Đăng xuất các thiết bị khác?',
    'Sign out others': 'Đăng xuất các thiết bị khác',
    'This keeps the current device signed in.':
        'Thiết bị hiện tại vẫn được đăng nhập.',
    'Try again': 'Thử lại',
    'Review devices logged into your account': 'Xem các thiết bị đã đăng nhập tài khoản',
    'Manage devices logged into your account': 'Quản lý các thiết bị đã đăng nhập tài khoản',
    'You can review and disconnect devices from a future update.':
        'Bạn có thể xem và ngắt kết nối thiết bị trong bản cập nhật sau.',
    'Current password': 'Mật khẩu hiện tại',
    'New password': 'Mật khẩu mới',
    'Confirm password': 'Xác nhận mật khẩu',
    'Save': 'Lưu',
    'Missing information': 'Thiếu thông tin',
    'Please complete all password fields.': 'Vui lòng điền đầy đủ các trường mật khẩu.',
    'Password mismatch': 'Mật khẩu không khớp',
    'New password and confirm password must match.':
        'Mật khẩu mới và mật khẩu xác nhận phải giống nhau.',
    'Password updated': 'Đã cập nhật mật khẩu',
    'Password has been changed.': 'Mật khẩu đã được thay đổi.',
    'Password update failed': 'Không thể cập nhật mật khẩu',
    'Privacy settings': 'Cài đặt quyền riêng tư',
    'Online status': 'Trạng thái trực tuyến',
    'Direct messages': 'Tin nhắn trực tiếp',
    'Allow users to message you directly': 'Cho phép người dùng nhắn tin trực tiếp cho bạn',
    'Review and remove people on your block list':
        'Xem và gỡ người dùng khỏi danh sách chặn',
    'OK': 'OK',
    'Could not update language': 'Không thể cập nhật ngôn ngữ',
    'Cache cleared': 'Đã xóa bộ nhớ đệm',
    'Temporary local settings have been reset without affecting your login session.':
        'Cài đặt tạm thời đã được đặt lại, phiên đăng nhập vẫn được giữ nguyên.',
    'Support': 'Hỗ trợ',
    'Help center': 'Trung tâm trợ giúp',
    'Guides and troubleshooting': 'Hướng dẫn và khắc phục sự cố',
    'Support articles will be added soon.': 'Bài viết hỗ trợ sẽ sớm được bổ sung.',
    'Send feedback': 'Gửi phản hồi',
    'Share ideas or report issues': 'Chia sẻ ý tưởng hoặc báo cáo sự cố',
    'Feedback form will be available in the next release.':
        'Biểu mẫu phản hồi sẽ có trong phiên bản tiếp theo.',
    'The selected audio file could not be read.':
        'Không thể đọc tệp âm thanh đã chọn.',
    'Choose an audio file up to 10 GB.':
        'Hãy chọn tệp âm thanh tối đa 10 GB.',
    'Cancel upload': 'Hủy tải lên',
    'The music upload response was incomplete.':
        'Phản hồi tải nhạc lên không đầy đủ.',
    'Unable to play Party music': 'Không thể phát nhạc trong Party',
    'Unable to play Party video': 'Không thể phát video trong Party',
    'The video platform could not play this link. Check that it is public and embeddable.':
        'Nền tảng video không phát được liên kết này. Hãy kiểm tra video ở chế độ công khai và cho phép nhúng.',
    'Unsupported video link': 'Liên kết video không được hỗ trợ',
    'Paste a public YouTube video or canonical TikTok video link.':
        'Dán liên kết video YouTube công khai hoặc liên kết TikTok chuẩn.',
    'Play a video link': 'Phát từ liên kết video',
    'Paste a YouTube or TikTok video URL': 'Dán URL video YouTube hoặc TikTok',
    'Video uses the official platform player. Each device may need a tap to start playback.':
        'Video phát qua trình phát chính thức của nền tảng. Mỗi thiết bị có thể cần chạm để bắt đầu phát.',
    'Add a music link': 'Thêm liên kết nhạc',
    'Paste a Spotify, YouTube, or TikTok link':
        'Dán liên kết Spotify, YouTube hoặc TikTok',
    'Paste a Spotify, YouTube, or TikTok link.':
        'Dán liên kết Spotify, YouTube hoặc TikTok.',
    'Links use official provider players. Each device may need a tap to start playback.':
        'Liên kết dùng trình phát chính thức của nền tảng. Mỗi thiết bị có thể cần chạm để bắt đầu phát.',
    'Unsupported music link': 'Liên kết nhạc không được hỗ trợ',
    'Unable to play linked media': 'Không thể phát nội dung liên kết',
    'YouTube player error code: @code': 'Mã lỗi trình phát YouTube: @code',
    'Spotify could not load this link. Check that it is available and embeddable.':
        'Spotify không thể tải liên kết này. Hãy kiểm tra nội dung còn khả dụng và cho phép nhúng.',
    'Tap to hear Party music': 'Chạm để nghe nhạc trong Party',
    'Unable to stop music': 'Không thể dừng nhạc',
    'Could not notify everyone in the Party that music stopped.':
        'Không thể thông báo cho mọi người trong Party rằng nhạc đã dừng.',
    'Unable to play music': 'Không thể phát nhạc',
    'Unable to control music': 'Không thể điều khiển nhạc',
    'Music stopped locally': 'Đã dừng nhạc trên thiết bị',
    'The Party could not be notified that playback stopped.':
        'Không thể thông báo cho phòng Party rằng nhạc đã dừng.',
    'Music paused locally': 'Đã tạm dừng nhạc trên thiết bị',
    'The Party could not be notified that playback paused.':
        'Không thể thông báo cho phòng Party rằng nhạc đã tạm dừng.',
    'Now playing': 'Đang phát',
    'Music paused': 'Nhạc đã tạm dừng',
    'Continue': 'Tiếp tục',
    'Choosing…': 'Đang chọn…',
    'Play Music': 'Phát nhạc',
    'Video link': 'Link video',
    'Music link': 'Liên kết nhạc',
    'Pause': 'Tạm dừng',
    'Resume': 'Phát tiếp',
    'Stop Music': 'Dừng nhạc',
    'How can we help?': 'Chúng tôi có thể giúp gì cho bạn?',
    'Find answers or contact our support team.':
        'Tìm câu trả lời hoặc liên hệ đội ngũ hỗ trợ.',
    'Search help articles': 'Tìm trong bài viết trợ giúp',
    'Frequently asked questions': 'Câu hỏi thường gặp',
    'No help articles match your search.':
        'Không tìm thấy câu trả lời phù hợp.',
    'Still need help?': 'Bạn vẫn cần hỗ trợ?',
    'Contact our support team by email.':
        'Liên hệ đội ngũ hỗ trợ qua email.',
    'Contact support': 'Liên hệ hỗ trợ',
    'Could not open email': 'Không thể mở ứng dụng email',
    'Please email us at @email': 'Vui lòng gửi email cho chúng tôi tại @email',
    'Vamper support request': 'Yêu cầu hỗ trợ Vamper',
    'Please describe the issue, what you expected to happen, and the steps to reproduce it.\n\nIf this is about a payment, include the order number. Do not include your password or full card details.':
        'Vui lòng mô tả sự cố, điều bạn mong đợi và các bước để gặp lại lỗi.\n\nNếu liên quan đến thanh toán, hãy gửi mã đơn hàng. Không gửi mật khẩu hoặc toàn bộ thông tin thẻ.',
    'I cannot sign in to my account': 'Tôi không thể đăng nhập vào tài khoản',
    'Check that your email and password are correct. If you forgot your password, use the password reset option on the sign-in screen. Contact support if you still cannot access your account.':
        'Hãy kiểm tra email và mật khẩu. Nếu quên mật khẩu, hãy dùng chức năng đặt lại mật khẩu ở màn hình đăng nhập. Liên hệ hỗ trợ nếu bạn vẫn không thể truy cập tài khoản.',
    'How do I change my language?': 'Tôi đổi ngôn ngữ như thế nào?',
    'Open Profile, tap Settings, then choose Language under App. Your selection is saved and applied to supported screens.':
        'Mở Hồ sơ, chọn Cài đặt, sau đó chọn Ngôn ngữ trong mục Ứng dụng. Lựa chọn sẽ được lưu và áp dụng cho các màn hình được hỗ trợ.',
    'Where can I see or buy VPC coins?': 'Tôi xem hoặc mua xu VPC ở đâu?',
    'Your coin balance appears at the top of Profile. Open the coin shop to view available packages and payment methods. If a completed payment does not appear, contact support with your order details before trying to pay again.':
        'Số dư xu hiển thị ở đầu trang Hồ sơ. Mở cửa hàng xu để xem các gói và phương thức thanh toán. Nếu thanh toán thành công nhưng xu chưa được cộng, hãy gửi thông tin đơn hàng cho bộ phận hỗ trợ trước khi thử thanh toán lần nữa.',
    'How do I send a gift in a Party?': 'Tôi gửi quà trong phòng Party thế nào?',
    'Open the Party room and choose a participant or tap Gift Host. Select a gift and confirm the purchase using your available VPC coins.':
        'Mở phòng Party, chọn người tham gia hoặc nhấn Tặng quà chủ phòng. Chọn món quà rồi xác nhận bằng số xu VPC hiện có.',
    'How can I manage privacy and blocked users?':
        'Tôi quản lý quyền riêng tư và người đã chặn ở đâu?',
    'Open Profile, then Settings. Privacy options and your blocked users list are available there.':
        'Mở Hồ sơ rồi chọn Cài đặt. Tại đây có các tùy chọn quyền riêng tư và danh sách người bạn đã chặn.',
    'How do I report a problem or give feedback?':
        'Tôi báo lỗi hoặc gửi góp ý thế nào?',
    'Use Contact support below to email us. Include what happened, the steps to reproduce it, and any relevant order number. Do not include your password or payment card details.':
        'Dùng nút Liên hệ hỗ trợ bên dưới để gửi email. Hãy mô tả sự cố, các bước để gặp lại lỗi và mã đơn hàng nếu có. Không gửi mật khẩu hoặc thông tin đầy đủ của thẻ thanh toán.',
    'Can I play music in a Party?': 'Tôi có thể phát nhạc trong phòng Party không?',
    'Party music sharing is currently available to the host on Android. It uses screen sharing, so review the confirmation before starting and share only audio you have permission to use.':
        'Hiện chủ phòng có thể chia sẻ nhạc trên Android. Tính năng dùng chia sẻ màn hình, hãy đọc thông báo xác nhận trước khi bắt đầu và chỉ chia sẻ âm thanh mà bạn có quyền sử dụng.',
  };

  static const _chinese = {
    'Discover': '发现',
    'Matches': '配对',
    'Party': '派对',
    'Messages': '消息',
    'Profile': '个人资料',
    'Send a GIF': '发送 GIF',
    'Choose GIF from device': '从设备选择 GIF',
    'GIF too large': 'GIF 文件过大',
    'Unsupported keyboard sticker': '不支持的键盘贴纸',
    'This keyboard sticker format is not supported.': '不支持此键盘贴纸格式。',
    'Unable to read keyboard sticker': '无法读取键盘贴纸',
    'The keyboard did not provide image data.': '键盘未提供图片数据。',
    'Keyboard sticker too large': '键盘贴纸过大',
    'Sticker images must be 5 MB or smaller.': '贴纸图片不得超过 5 MB。',
    'Unable to send keyboard sticker': '无法发送键盘贴纸',
    'Please try a smaller sticker or use the Vamper sticker picker.':
        '请尝试较小的贴纸，或使用 Vamper 贴纸选择器。',
    'GIF files must be 10 MB or smaller.': 'GIF 文件不得超过 10 MB。',
    'Choose a GIF that is 10 MB or smaller.': '请选择不超过 10 MB 的 GIF。',
    'The selected GIF could not be read.': '无法读取所选 GIF 文件。',
    'Unable to send GIF': '无法发送 GIF',
    'Unable to send sticker': '无法发送贴纸',
    'Emojis (😊)': '表情符号 (😊)',
    'Vamper Exclusive (💎)': 'Vamper 专属贴纸 (💎)',
    'Love': '爱',
    'Adore': '喜爱',
    'Hug': '拥抱',
    'Kiss': '亲吻',
    'Rose': '玫瑰',
    'Celebrate': '庆祝',
    'Sparkle': '闪耀',
    'Unicorn': '独角兽',
    'Crown': '皇冠',
    'Fire': '火焰',
    'Teddy bear': '泰迪熊',
    'Laugh': '大笑',
    'Wow': '哇',
    'Great': '很棒',
    'Please': '拜托',
    'Cool': '酷',
    'Sleepy': '困倦',
    'Cat love': '爱猫',
    'My profile QR code': '我的个人资料二维码',
    'Share QR code': '分享二维码',
    'Unable to share QR code': '无法分享二维码',
    'Scan profile QR code': '扫描个人资料二维码',
    'Scan this code to open the profile in Vamper.':
        '扫描此二维码以在 Vamper 中打开个人资料。',
    'Place the profile QR code inside the frame.':
        '将个人资料二维码放入框内。',
    'Camera access is required to scan QR codes.':
        '扫描二维码需要相机权限。',
    'Profile link copied': '个人资料链接已复制',
    'Copy link': '复制链接',
    'Copied': '已复制',
    'Share': '分享',
    'My Vamper profile': '我的 Vamper 个人资料',
    'Unable to share profile link': '无法分享个人资料链接',
    'No moments shared yet.': '还没有动态。',
    'Be the first to share a moment!': '来分享第一条动态吧！',
    'Find Your Match': '寻找心仪对象',
    'Random Interactions': '随机互动',
    'Soul Match': '灵魂匹配',
    'Voice Match': '语音匹配',
    'Lover Card': '缘分卡片',
    'Daily Discovery': '每日发现',
    'Start Swiping': '开始浏览',
    'Find people near you right now': '立即发现附近的人',
    'Your Matches': '你的配对',
    'Match with someone to start chatting!': '配对成功后即可开始聊天！',
    'Verified': '已认证',
    'Vamper member': 'Vamper 会员',
    'View profile': '查看个人资料',
    'Edit profile': '编辑个人资料',
    'Gift Collection': '礼物收藏',
    'Gifts you have received': '你收到的礼物',
    'Item Store': '道具商店',
    'Avatars and profile frames': '头像和个人资料边框',
    'Settings': '设置',
    'Privacy and app preferences': '隐私和应用偏好设置',
    'Help & Support': '帮助与支持',
    'Get help with your account': '获取账户帮助',
    'Log out': '退出登录',
    'Sign out of this account': '退出当前账户',
    'Log out?': '要退出登录吗？',
    'You can sign back in at any time.': '你可以随时重新登录。',
    'Cancel': '取消',
    'Verify': '验证',
    'Language': '语言',
    'Choose language': '选择语言',
    'Apply language?': '应用此语言？',
    'The selected language will be applied immediately to supported screens.':
        '所选语言将立即应用于支持的页面。',
    'Apply': '应用',
    'Language updated': '语言已更新',
    'English': '英语',
    'Vietnamese': '越南语',
    'Simplified Chinese': '简体中文',
    'French': '法语',
    'Account': '账户',
    'Privacy': '隐私',
    'Notifications': '通知',
    'Security': '安全',
    'App': '应用',
    'Dark mode': '深色模式',
    'Use dark theme for low-light browsing': '在光线较暗时使用深色主题',
    'Clear cache': '清除缓存',
    'Clear image cache': '清除图像缓存',
    'Free temporary in-memory image data': '释放临时内存图像数据',
    'Image cache cleared': '图像缓存已清除',
    'Temporary in-memory image data was cleared. Your settings and sign-in were kept.':
        '临时内存图像数据已清除，设置和登录状态均已保留。',
    'Could not load settings': '无法加载设置',
    'Could not save setting': '无法保存设置',
    'Could not load security status': '无法加载安全状态',
    'Security update failed': '安全设置更新失败',
    'Could not sign out device': '无法退出设备',
    'Could not sign out devices': '无法退出这些设备',
    'Sessions updated': '会话已更新',
    'Other sessions signed out.': '其他会话已退出。',
    'Remove temporary app data': '删除应用临时数据',
    'Name, bio, interests, photo': '姓名、简介、兴趣和照片',
    'Change password': '修改密码',
    'Update your login password': '更新登录密码',
    'Blocked users': '已屏蔽用户',
    'Manage your block list': '管理屏蔽列表',
    'Private profile': '私密个人资料',
    'Cover photo': '封面照片',
    'Add a cover photo': '添加封面照片',
    'Change cover photo': '更换封面照片',
    'Cover photo updated!': '封面照片已更新！',
    'The server did not confirm saving the cover photo. Update the profile API, then try again.':
        '服务器未确认封面照片已保存。请更新个人资料 API 后重试。',
    'Only mutual followers can see profile details and posts.':
        '只有互相关注的用户才能查看个人资料详情和帖子。',
    'Profile Unavailable': '无法查看个人资料',
    'This profile is unavailable because one account has blocked the other.':
        '由于其中一个账户屏蔽了另一个账户，无法查看此个人资料。',
    'Unable to load this profile. Please try again.':
        '无法加载此个人资料，请重试。',
    'Only approved people can view your profile': '仅获准用户可以查看你的个人资料',
    'Only mutual followers can view your profile': '仅互相关注的用户可以查看此个人资料',
    'Show online status': '显示在线状态',
    'Let others see when you are active': '让其他人看到你的在线状态',
    'Show in search results': '显示在搜索结果中',
    'Allow others to discover your profile': '允许其他人发现你的个人资料',
    'Allow direct messages': '允许私信',
    'Let users message you without match': '允许未配对用户给你发消息',
    'Push notifications': '推送通知',
    'In-app notifications': '应用内通知',
    'Alerts appear while the app is open': '仅在应用打开时显示提醒',
    'Alerts for likes, messages and party updates': '点赞、消息和派对更新提醒',
    'Follower alerts': '新关注提醒',
    'When someone follows your profile': '有人关注你的个人资料时',
    'Party alerts': '派对提醒',
    'Gifts and updates from Party rooms': '派对房间的礼物和更新',
    'Two-factor authentication': '双重身份验证',
    'Authenticator verification': '身份验证器验证',
    'Authenticator verification failed': '身份验证器验证失败',
    'Authenticator code': '身份验证码',
    'Enter the six-digit code from your authenticator app.':
        '输入身份验证器应用中的六位代码。',
    'The sign-in challenge is invalid.': '登录验证请求无效。',
    'Checking status': '正在检查状态',
    'Enabled': '已启用',
    'Disabled': '已停用',
    'Set up authenticator app': '设置身份验证器应用',
    'Add this key to your authenticator app:': '将此密钥添加到身份验证器应用：',
    'Enter the current six-digit authenticator code.': '输入当前的六位身份验证码。',
    'Turn off two-factor authentication': '关闭双重身份验证',
    'Security updated': '安全设置已更新',
    'Two-factor authentication enabled.': '双重身份验证已启用。',
    'Two-factor authentication disabled.': '双重身份验证已停用。',
    'Add an extra layer of security': '增加一层安全保护',
    'This feature will be enabled in the next security update.': '此功能将在下次安全更新中启用。',
    'Active sessions': '活跃会话',
    'This device': '此设备',
    'Signed-in device': '已登录设备',
    'Unknown device': '未知设备',
    'Device': '设备',
    'Current': '当前设备',
    'No active sessions': '没有活跃会话',
    'Sign out this device?': '退出此设备？',
    'This device will need to sign in again.': '此设备需要重新登录。',
    'Sign out': '退出登录',
    'Sign out other devices': '退出其他设备',
    'Sign out other devices?': '退出其他设备？',
    'Sign out others': '退出其他设备',
    'This keeps the current device signed in.': '当前设备将保持登录。',
    'Try again': '重试',
    'Review devices logged into your account': '查看已登录你账户的设备',
    'Manage devices logged into your account': '管理已登录你账户的设备',
    'You can review and disconnect devices from a future update.': '你可以在后续更新中查看并断开设备。',
    'Current password': '当前密码',
    'New password': '新密码',
    'Confirm password': '确认密码',
    'Save': '保存',
    'Missing information': '信息不完整',
    'Please complete all password fields.': '请填写所有密码字段。',
    'Password mismatch': '密码不匹配',
    'New password and confirm password must match.': '新密码和确认密码必须一致。',
    'Password updated': '密码已更新',
    'Password has been changed.': '密码已更改。',
    'Password update failed': '密码更新失败',
    'Privacy settings': '隐私设置',
    'Online status': '在线状态',
    'Direct messages': '私信',
    'Allow users to message you directly': '允许用户直接给你发消息',
    'Review and remove people on your block list': '查看并移除屏蔽列表中的用户',
    'OK': '确定',
    'Could not update language': '无法更新语言',
    'Cache cleared': '缓存已清除',
    'Temporary local settings have been reset without affecting your login session.':
        '临时本地设置已重置，不会影响你的登录状态。',
    'Support': '支持',
    'Help center': '帮助中心',
    'Guides and troubleshooting': '指南和故障排除',
    'Support articles will be added soon.': '帮助文章即将推出。',
    'Send feedback': '发送反馈',
    'Share ideas or report issues': '分享想法或报告问题',
    'Feedback form will be available in the next release.': '反馈表单将在下一个版本推出。',
    'The selected audio file could not be read.': '无法读取所选音频文件。',
    'Choose an audio file up to 10 GB.': '请选择不超过 10 GB 的音频文件。',
    'Cancel upload': '取消上传',
    'The music upload response was incomplete.': '音乐上传响应不完整。',
    'Unable to play Party music': '无法播放派对音乐',
    'Unable to play Party video': '无法播放派对视频',
    'The video platform could not play this link. Check that it is public and embeddable.': '视频平台无法播放此链接。请确认视频为公开内容且允许嵌入。',
    'Unsupported video link': '不支持的视频链接',
    'Paste a public YouTube video or canonical TikTok video link.': '请粘贴公开的 YouTube 视频链接或标准 TikTok 视频链接。',
    'Play a video link': '播放视频链接',
    'Paste a YouTube or TikTok video URL': '粘贴 YouTube 或 TikTok 视频网址',
    'Video uses the official platform player. Each device may need a tap to start playback.': '视频通过平台官方播放器播放。每台设备可能都需要点按才能开始播放。',
    'Add a music link': '添加音乐链接',
    'Paste a Spotify, YouTube, or TikTok link': '粘贴 Spotify、YouTube 或 TikTok 链接',
    'Paste a Spotify, YouTube, or TikTok link.': '粘贴 Spotify、YouTube 或 TikTok 链接。',
    'Links use official provider players. Each device may need a tap to start playback.': '链接使用平台官方播放器。每台设备可能都需要点按才能开始播放。',
    'Unsupported music link': '不支持的音乐链接',
    'Unable to play linked media': '无法播放链接内容',
    'YouTube player error code: @code': 'YouTube 播放器错误代码：@code',
    'Spotify could not load this link. Check that it is available and embeddable.': 'Spotify 无法加载此链接。请确认内容仍可用且允许嵌入。',
    'Tap to hear Party music': '点击收听派对音乐',
    'Unable to stop music': '无法停止音乐',
    'Could not notify everyone in the Party that music stopped.': '无法通知派对中的所有人音乐已停止。',
    'Unable to play music': '无法播放音乐',
    'Unable to control music': '无法控制音乐',
    'Music stopped locally': '已在本机停止音乐',
    'The Party could not be notified that playback stopped.': '无法通知 Party 房间音乐已停止。',
    'Music paused locally': '已在本机暂停音乐',
    'The Party could not be notified that playback paused.': '无法通知 Party 房间音乐已暂停。',
    'Now playing': '正在播放',
    'Music paused': '音乐已暂停',
    'Continue': '继续',
    'Choosing…': '正在选择…',
    'Play Music': '播放音乐',
    'Video link': '视频链接',
    'Music link': '音乐链接',
    'Pause': '暂停',
    'Resume': '继续播放',
    'Stop Music': '停止音乐',
    'How can we help?': '我们可以为你提供什么帮助？',
    'Find answers or contact our support team.': '查找答案或联系支持团队。',
    'Search help articles': '搜索帮助文章',
    'Frequently asked questions': '常见问题',
    'No help articles match your search.': '没有找到匹配的帮助文章。',
    'Still need help?': '仍需要帮助？',
    'Contact our support team by email.': '通过电子邮件联系我们的支持团队。',
    'Contact support': '联系支持',
    'Could not open email': '无法打开邮件应用',
    'Please email us at @email': '请发送邮件至 @email',
    'Vamper support request': 'Vamper 支持请求',
    'Please describe the issue, what you expected to happen, and the steps to reproduce it.\n\nIf this is about a payment, include the order number. Do not include your password or full card details.':
        '请描述问题、预期结果以及重现问题的步骤。\n\n如果问题与付款有关，请提供订单号。请勿提供密码或完整银行卡信息。',
    'I cannot sign in to my account': '我无法登录账户',
    'Check that your email and password are correct. If you forgot your password, use the password reset option on the sign-in screen. Contact support if you still cannot access your account.':
        '请确认邮箱和密码正确。如果忘记密码，请使用登录页面上的重置密码选项。如果仍无法登录，请联系支持团队。',
    'How do I change my language?': '如何更改语言？',
    'Open Profile, tap Settings, then choose Language under App. Your selection is saved and applied to supported screens.':
        '打开个人资料，点击设置，然后在应用部分选择语言。所选语言会保存并应用于支持的页面。',
    'Where can I see or buy VPC coins?': '在哪里查看或购买 VPC 金币？',
    'Your coin balance appears at the top of Profile. Open the coin shop to view available packages and payment methods. If a completed payment does not appear, contact support with your order details before trying to pay again.':
        '金币余额显示在个人资料页面顶部。打开金币商店可查看套餐和支付方式。如果付款成功但金币未到账，请先联系支持团队并提供订单信息，不要重复付款。',
    'How do I send a gift in a Party?': '如何在 Party 房间送礼物？',
    'Open the Party room and choose a participant or tap Gift Host. Select a gift and confirm the purchase using your available VPC coins.':
        '打开 Party 房间，选择参与者或点击赠送礼物给房主。选择礼物并使用可用的 VPC 金币确认。',
    'How can I manage privacy and blocked users?': '如何管理隐私和已屏蔽用户？',
    'Open Profile, then Settings. Privacy options and your blocked users list are available there.':
        '打开个人资料，然后选择设置。你可以在那里管理隐私选项和已屏蔽用户。',
    'How do I report a problem or give feedback?': '如何报告问题或提供反馈？',
    'Use Contact support below to email us. Include what happened, the steps to reproduce it, and any relevant order number. Do not include your password or payment card details.':
        '使用下方的联系支持按钮发送邮件。请描述问题、重现步骤以及相关订单号。请勿提供密码或完整银行卡信息。',
    'Can I play music in a Party?': '我可以在 Party 房间播放音乐吗？',
    'Party music sharing is currently available to the host on Android. It uses screen sharing, so review the confirmation before starting and share only audio you have permission to use.':
        '目前仅支持 Android 房主在 Party 房间分享音乐。此功能会共享屏幕，请在开始前阅读确认信息，并且只分享你有权使用的音频。',
  };

  static const _french = {
    'Discover': 'Découvrir',
    'Matches': 'Rencontres',
    'Party': 'Soirée',
    'Messages': 'Messages',
    'Profile': 'Profil',
    'Send a GIF': 'Envoyer un GIF',
    'Choose GIF from device': 'Choisir un GIF sur l’appareil',
    'GIF too large': 'GIF trop volumineux',
    'Unsupported keyboard sticker': 'Autocollant du clavier non pris en charge',
    'This keyboard sticker format is not supported.':
        'Ce format d’autocollant du clavier n’est pas pris en charge.',
    'Unable to read keyboard sticker':
        'Impossible de lire l’autocollant du clavier',
    'The keyboard did not provide image data.':
        'Le clavier n’a fourni aucune donnée d’image.',
    'Keyboard sticker too large': 'Autocollant du clavier trop volumineux',
    'Sticker images must be 5 MB or smaller.':
        'Les images d’autocollant doivent faire 5 Mo ou moins.',
    'Unable to send keyboard sticker':
        'Impossible d’envoyer l’autocollant du clavier',
    'Please try a smaller sticker or use the Vamper sticker picker.':
        'Essayez un autocollant plus petit ou utilisez le sélecteur Vamper.',
    'GIF files must be 10 MB or smaller.':
        'Les fichiers GIF doivent faire 10 Mo ou moins.',
    'Choose a GIF that is 10 MB or smaller.':
        'Choisissez un GIF de 10 Mo ou moins.',
    'The selected GIF could not be read.':
        'Impossible de lire le GIF sélectionné.',
    'Unable to send GIF': 'Impossible d’envoyer le GIF',
    'Unable to send sticker': 'Impossible d’envoyer l’autocollant',
    'Emojis (😊)': 'Émojis (😊)',
    'Vamper Exclusive (💎)': 'Autocollants exclusifs Vamper (💎)',
    'Love': 'Amour',
    'Adore': 'Adoration',
    'Hug': 'Câlin',
    'Kiss': 'Bisou',
    'Rose': 'Rose',
    'Celebrate': 'Célébrer',
    'Sparkle': 'Étincelle',
    'Unicorn': 'Licorne',
    'Crown': 'Couronne',
    'Fire': 'Feu',
    'Teddy bear': 'Ours en peluche',
    'Laugh': 'Rire',
    'Wow': 'Waouh',
    'Great': 'Super',
    'Please': 'S’il vous plaît',
    'Cool': 'Cool',
    'Sleepy': 'Somnolent',
    'Cat love': 'Amour des chats',
    'My profile QR code': 'Mon code QR de profil',
    'Share QR code': 'Partager le code QR',
    'Unable to share QR code': 'Impossible de partager le code QR',
    'Scan profile QR code': 'Scanner le code QR du profil',
    'Scan this code to open the profile in Vamper.':
        'Scannez ce code pour ouvrir le profil dans Vamper.',
    'Place the profile QR code inside the frame.':
        'Placez le code QR du profil dans le cadre.',
    'Camera access is required to scan QR codes.':
        'L’accès à la caméra est nécessaire pour scanner les codes QR.',
    'Profile link copied': 'Lien du profil copié',
    'Copy link': 'Copier le lien',
    'Copied': 'Copié',
    'Share': 'Partager',
    'My Vamper profile': 'Mon profil Vamper',
    'Unable to share profile link': 'Impossible de partager le lien du profil',
    'No moments shared yet.': 'Aucun moment partagé pour le moment.',
    'Be the first to share a moment!': 'Soyez le premier à partager un moment !',
    'Find Your Match': 'Trouvez votre partenaire',
    'Random Interactions': 'Rencontres aléatoires',
    'Soul Match': 'Connexion d’âmes',
    'Voice Match': 'Rencontre vocale',
    'Lover Card': 'Carte de rencontre',
    'Daily Discovery': 'Découverte quotidienne',
    'Start Swiping': 'Commencer à parcourir',
    'Find people near you right now': 'Trouvez des personnes près de vous',
    'Your Matches': 'Vos rencontres',
    'Match with someone to start chatting!':
        'Faites une rencontre pour commencer à discuter !',
    'Verified': 'Vérifié',
    'Vamper member': 'Membre Vamper',
    'View profile': 'Voir le profil',
    'Edit profile': 'Modifier le profil',
    'Gift Collection': 'Collection de cadeaux',
    'Gifts you have received': 'Cadeaux reçus',
    'Item Store': 'Boutique',
    'Avatars and profile frames': 'Avatars et cadres de profil',
    'Settings': 'Paramètres',
    'Privacy and app preferences': 'Confidentialité et préférences',
    'Help & Support': 'Aide et assistance',
    'Get help with your account': 'Obtenir de l’aide pour votre compte',
    'Log out': 'Se déconnecter',
    'Sign out of this account': 'Se déconnecter de ce compte',
    'Log out?': 'Se déconnecter ?',
    'You can sign back in at any time.':
        'Vous pourrez vous reconnecter à tout moment.',
    'Cancel': 'Annuler',
    'Verify': 'Vérifier',
    'Language': 'Langue',
    'Choose language': 'Choisir la langue',
    'Apply language?': 'Appliquer cette langue ?',
    'The selected language will be applied immediately to supported screens.':
        'La langue choisie sera appliquée immédiatement aux écrans pris en charge.',
    'Apply': 'Appliquer',
    'Language updated': 'Langue mise à jour',
    'English': 'Anglais',
    'Vietnamese': 'Vietnamien',
    'Simplified Chinese': 'Chinois simplifié',
    'French': 'Français',
    'Account': 'Compte',
    'Privacy': 'Confidentialité',
    'Notifications': 'Notifications',
    'Security': 'Sécurité',
    'App': 'Application',
    'Dark mode': 'Mode sombre',
    'Use dark theme for low-light browsing':
        'Utiliser le thème sombre lorsque la luminosité est faible',
    'Clear cache': 'Vider le cache',
    'Clear image cache': 'Vider le cache des images',
    'Free temporary in-memory image data': 'Libérer les images temporaires en mémoire',
    'Image cache cleared': 'Cache des images vidé',
    'Temporary in-memory image data was cleared. Your settings and sign-in were kept.':
        'Les images temporaires en mémoire ont été supprimées. Vos réglages et votre connexion sont conservés.',
    'Could not load settings': 'Impossible de charger les réglages',
    'Could not save setting': 'Impossible d’enregistrer le réglage',
    'Could not load security status': 'Impossible de charger l’état de sécurité',
    'Security update failed': 'Échec de la mise à jour de sécurité',
    'Could not sign out device': 'Impossible de déconnecter cet appareil',
    'Could not sign out devices': 'Impossible de déconnecter les appareils',
    'Sessions updated': 'Sessions mises à jour',
    'Other sessions signed out.': 'Les autres sessions ont été déconnectées.',
    'Remove temporary app data': 'Supprimer les données temporaires',
    'Name, bio, interests, photo': 'Nom, bio, centres d’intérêt, photo',
    'Change password': 'Modifier le mot de passe',
    'Update your login password': 'Mettre à jour votre mot de passe',
    'Blocked users': 'Utilisateurs bloqués',
    'Manage your block list': 'Gérer votre liste de blocage',
    'Private profile': 'Profil privé',
    'Cover photo': 'Photo de couverture',
    'Add a cover photo': 'Ajouter une photo de couverture',
    'Change cover photo': 'Changer la photo de couverture',
    'Cover photo updated!': 'Photo de couverture mise à jour !',
    'The server did not confirm saving the cover photo. Update the profile API, then try again.':
        'Le serveur n’a pas confirmé l’enregistrement de la photo de couverture. Mettez à jour l’API du profil puis réessayez.',
    'Only mutual followers can see profile details and posts.':
        'Seules les personnes qui se suivent mutuellement peuvent voir les détails du profil et les publications.',
    'Profile Unavailable': 'Profil indisponible',
    'This profile is unavailable because one account has blocked the other.':
        'Ce profil est indisponible car l’un des comptes a bloqué l’autre.',
    'Unable to load this profile. Please try again.':
        'Impossible de charger ce profil. Veuillez réessayer.',
    'Only approved people can view your profile':
        'Seules les personnes autorisées peuvent voir votre profil',
    'Only mutual followers can view your profile':
        'Seules les personnes qui se suivent mutuellement peuvent voir ce profil',
    'Show online status': 'Afficher le statut en ligne',
    'Let others see when you are active': 'Indiquer aux autres lorsque vous êtes actif',
    'Show in search results': 'Apparaître dans les résultats de recherche',
    'Allow others to discover your profile': 'Permettre aux autres de trouver votre profil',
    'Allow direct messages': 'Autoriser les messages directs',
    'Let users message you without match': 'Autoriser les messages sans rencontre préalable',
    'Push notifications': 'Notifications push',
    'In-app notifications': 'Notifications dans l’application',
    'Alerts appear while the app is open': 'Les alertes s’affichent lorsque l’application est ouverte',
    'Alerts for likes, messages and party updates':
        'Alertes pour les mentions J’aime, messages et soirées',
    'Follower alerts': 'Alertes de nouveaux abonnés',
    'When someone follows your profile': 'Lorsqu’une personne suit votre profil',
    'Party alerts': 'Alertes Party',
    'Gifts and updates from Party rooms': 'Cadeaux et actualités des salons Party',
    'Two-factor authentication': 'Authentification à deux facteurs',
    'Authenticator verification': 'Vérification par application d’authentification',
    'Authenticator verification failed': 'Échec de la vérification par authentificateur',
    'Authenticator code': 'Code d’authentification',
    'Enter the six-digit code from your authenticator app.':
        'Saisissez le code à six chiffres de votre application d’authentification.',
    'The sign-in challenge is invalid.': 'La demande de connexion est invalide.',
    'Checking status': 'Vérification de l’état',
    'Enabled': 'Activé',
    'Disabled': 'Désactivé',
    'Set up authenticator app': 'Configurer l’application d’authentification',
    'Add this key to your authenticator app:':
        'Ajoutez cette clé à votre application d’authentification :',
    'Enter the current six-digit authenticator code.':
        'Saisissez le code d’authentification actuel à six chiffres.',
    'Turn off two-factor authentication': 'Désactiver l’authentification à deux facteurs',
    'Security updated': 'Sécurité mise à jour',
    'Two-factor authentication enabled.': 'Authentification à deux facteurs activée.',
    'Two-factor authentication disabled.': 'Authentification à deux facteurs désactivée.',
    'Add an extra layer of security': 'Ajouter une couche de sécurité',
    'This feature will be enabled in the next security update.':
        'Cette fonctionnalité sera activée lors d’une prochaine mise à jour de sécurité.',
    'Active sessions': 'Sessions actives',
    'This device': 'Cet appareil',
    'Signed-in device': 'Appareil connecté',
    'Unknown device': 'Appareil inconnu',
    'Device': 'Appareil',
    'Current': 'Actuel',
    'No active sessions': 'Aucune session active',
    'Sign out this device?': 'Déconnecter cet appareil ?',
    'This device will need to sign in again.':
        'Cet appareil devra se reconnecter.',
    'Sign out': 'Déconnexion',
    'Sign out other devices': 'Déconnecter les autres appareils',
    'Sign out other devices?': 'Déconnecter les autres appareils ?',
    'Sign out others': 'Déconnecter les autres',
    'This keeps the current device signed in.':
        'La session de cet appareil restera active.',
    'Try again': 'Réessayer',
    'Review devices logged into your account': 'Voir les appareils connectés à votre compte',
    'Manage devices logged into your account': 'Gérer les appareils connectés à votre compte',
    'You can review and disconnect devices from a future update.':
        'Vous pourrez consulter et déconnecter les appareils lors d’une prochaine mise à jour.',
    'Current password': 'Mot de passe actuel',
    'New password': 'Nouveau mot de passe',
    'Confirm password': 'Confirmer le mot de passe',
    'Save': 'Enregistrer',
    'Missing information': 'Informations manquantes',
    'Please complete all password fields.': 'Veuillez remplir tous les champs de mot de passe.',
    'Password mismatch': 'Les mots de passe ne correspondent pas',
    'New password and confirm password must match.':
        'Le nouveau mot de passe et sa confirmation doivent être identiques.',
    'Password updated': 'Mot de passe mis à jour',
    'Password has been changed.': 'Le mot de passe a été modifié.',
    'Password update failed': 'Échec de la mise à jour du mot de passe',
    'Privacy settings': 'Paramètres de confidentialité',
    'Online status': 'Statut en ligne',
    'Direct messages': 'Messages directs',
    'Allow users to message you directly': 'Autoriser les utilisateurs à vous écrire directement',
    'Review and remove people on your block list':
        'Voir et retirer des personnes de votre liste de blocage',
    'OK': 'OK',
    'Could not update language': 'Impossible de mettre à jour la langue',
    'Cache cleared': 'Cache vidé',
    'Temporary local settings have been reset without affecting your login session.':
        'Les paramètres locaux temporaires ont été réinitialisés sans fermer votre session.',
    'Support': 'Assistance',
    'Help center': 'Centre d’aide',
    'Guides and troubleshooting': 'Guides et dépannage',
    'Support articles will be added soon.': 'Les articles d’aide seront bientôt disponibles.',
    'Send feedback': 'Envoyer un avis',
    'Share ideas or report issues': 'Partager une idée ou signaler un problème',
    'Feedback form will be available in the next release.':
        'Le formulaire de commentaires sera disponible dans la prochaine version.',
    'The selected audio file could not be read.':
        'Impossible de lire le fichier audio sélectionné.',
    'Choose an audio file up to 10 GB.':
        'Choisissez un fichier audio de 10 Go maximum.',
    'Cancel upload': 'Annuler le téléversement',
    'The music upload response was incomplete.':
        'La réponse de téléversement de la musique est incomplète.',
    'Unable to play Party music': 'Impossible de lire la musique de la Party',
    'Unable to play Party video': 'Impossible de lire la vidéo de la Party',
    'The video platform could not play this link. Check that it is public and embeddable.':
        'La plateforme vidéo ne peut pas lire ce lien. Vérifiez que la vidéo est publique et intégrable.',
    'Unsupported video link': 'Lien vidéo non pris en charge',
    'Paste a public YouTube video or canonical TikTok video link.':
        'Collez un lien vidéo YouTube public ou un lien TikTok canonique.',
    'Play a video link': 'Lire un lien vidéo',
    'Paste a YouTube or TikTok video URL': 'Collez l’URL d’une vidéo YouTube ou TikTok',
    'Video uses the official platform player. Each device may need a tap to start playback.':
        'La vidéo utilise le lecteur officiel de la plateforme. Chaque appareil peut nécessiter un toucher pour démarrer la lecture.',
    'Add a music link': 'Ajouter un lien musical',
    'Paste a Spotify, YouTube, or TikTok link':
        'Collez un lien Spotify, YouTube ou TikTok',
    'Paste a Spotify, YouTube, or TikTok link.':
        'Collez un lien Spotify, YouTube ou TikTok.',
    'Links use official provider players. Each device may need a tap to start playback.':
        'Les liens utilisent les lecteurs officiels. Chaque appareil peut nécessiter un toucher pour démarrer la lecture.',
    'Unsupported music link': 'Lien musical non pris en charge',
    'Unable to play linked media': 'Impossible de lire le contenu lié',
    'YouTube player error code: @code': 'Code d’erreur du lecteur YouTube : @code',
    'Spotify could not load this link. Check that it is available and embeddable.':
        'Spotify ne peut pas charger ce lien. Vérifiez que le contenu est disponible et intégrable.',
    'Tap to hear Party music': 'Touchez pour écouter la musique de la Party',
    'Unable to stop music': 'Impossible d’arrêter la musique',
    'Could not notify everyone in the Party that music stopped.':
        'Impossible d’informer tous les membres de la Party de l’arrêt de la musique.',
    'Unable to play music': 'Impossible de lire la musique',
    'Unable to control music': 'Impossible de contrôler la musique',
    'Music stopped locally': 'Lecture arrêtée sur cet appareil',
    'The Party could not be notified that playback stopped.':
        'Impossible d’informer la Party de l’arrêt de la lecture.',
    'Music paused locally': 'Lecture mise en pause sur cet appareil',
    'The Party could not be notified that playback paused.':
        'Impossible d’informer la Party de la mise en pause.',
    'Now playing': 'En cours de lecture',
    'Music paused': 'Musique en pause',
    'Continue': 'Continuer',
    'Choosing…': 'Sélection…',
    'Play Music': 'Lire la musique',
    'Video link': 'Lien vidéo',
    'Music link': 'Lien musical',
    'Pause': 'Pause',
    'Resume': 'Reprendre',
    'Stop Music': 'Arrêter la musique',
    'How can we help?': 'Comment pouvons-nous vous aider ?',
    'Find answers or contact our support team.':
        'Trouvez des réponses ou contactez notre équipe d’assistance.',
    'Search help articles': 'Rechercher dans les articles d’aide',
    'Frequently asked questions': 'Questions fréquentes',
    'No help articles match your search.':
        'Aucun article d’aide ne correspond à votre recherche.',
    'Still need help?': 'Vous avez encore besoin d’aide ?',
    'Contact our support team by email.':
        'Contactez notre équipe d’assistance par e-mail.',
    'Contact support': 'Contacter l’assistance',
    'Could not open email': 'Impossible d’ouvrir l’application e-mail',
    'Please email us at @email': 'Envoyez-nous un e-mail à @email',
    'Vamper support request': 'Demande d’assistance Vamper',
    'Please describe the issue, what you expected to happen, and the steps to reproduce it.\n\nIf this is about a payment, include the order number. Do not include your password or full card details.':
        'Veuillez décrire le problème, le résultat attendu et les étapes pour le reproduire.\n\nS’il s’agit d’un paiement, indiquez le numéro de commande. N’indiquez ni votre mot de passe ni les données complètes de votre carte.',
    'I cannot sign in to my account': 'Je ne peux pas me connecter à mon compte',
    'Check that your email and password are correct. If you forgot your password, use the password reset option on the sign-in screen. Contact support if you still cannot access your account.':
        'Vérifiez votre adresse e-mail et votre mot de passe. Si vous avez oublié votre mot de passe, utilisez l’option de réinitialisation sur l’écran de connexion. Contactez l’assistance si vous ne pouvez toujours pas accéder à votre compte.',
    'How do I change my language?': 'Comment changer la langue ?',
    'Open Profile, tap Settings, then choose Language under App. Your selection is saved and applied to supported screens.':
        'Ouvrez Profil, appuyez sur Paramètres, puis choisissez Langue dans la section Application. Votre choix est enregistré et appliqué aux écrans pris en charge.',
    'Where can I see or buy VPC coins?': 'Où voir ou acheter des pièces VPC ?',
    'Your coin balance appears at the top of Profile. Open the coin shop to view available packages and payment methods. If a completed payment does not appear, contact support with your order details before trying to pay again.':
        'Votre solde apparaît en haut du Profil. Ouvrez la boutique de pièces pour consulter les offres et moyens de paiement. Si un paiement confirmé n’apparaît pas, contactez l’assistance avec les détails de la commande avant de réessayer.',
    'How do I send a gift in a Party?': 'Comment offrir un cadeau dans une Party ?',
    'Open the Party room and choose a participant or tap Gift Host. Select a gift and confirm the purchase using your available VPC coins.':
        'Ouvrez la Party, choisissez un participant ou appuyez sur Offrir au propriétaire. Sélectionnez un cadeau et confirmez avec vos pièces VPC disponibles.',
    'How can I manage privacy and blocked users?':
        'Comment gérer la confidentialité et les utilisateurs bloqués ?',
    'Open Profile, then Settings. Privacy options and your blocked users list are available there.':
        'Ouvrez Profil, puis Paramètres. Vous y trouverez les options de confidentialité et la liste des utilisateurs bloqués.',
    'How do I report a problem or give feedback?':
        'Comment signaler un problème ou donner un avis ?',
    'Use Contact support below to email us. Include what happened, the steps to reproduce it, and any relevant order number. Do not include your password or payment card details.':
        'Utilisez le bouton Contacter l’assistance ci-dessous. Décrivez le problème, les étapes pour le reproduire et le numéro de commande si nécessaire. N’indiquez pas votre mot de passe ni les données complètes de votre carte.',
    'Can I play music in a Party?': 'Puis-je diffuser de la musique dans une Party ?',
    'Party music sharing is currently available to the host on Android. It uses screen sharing, so review the confirmation before starting and share only audio you have permission to use.':
        'Le partage de musique est actuellement disponible pour l’hôte sur Android. Cette fonction utilise le partage d’écran : lisez l’avertissement avant de commencer et ne diffusez que des fichiers audio que vous êtes autorisé à utiliser.',
  };

  static const _walletEnglish = {
    'Coin Store': 'Coin Store',
    'YOUR VPC BALANCE': 'YOUR VPC BALANCE',
    'Choose your coins': 'Choose your coins',
    'Pick a package that suits you': 'Pick a package that suits you',
    'Payment method': 'Payment method',
    'Market prices': 'Market prices',
    'Current market prices are unavailable.':
        'Current market prices are unavailable.',
    'Refresh market prices': 'Refresh market prices',
    'My top-ups': 'My top-ups',
    'Top-up history': 'Top-up history',
    'Recent payments and open checkouts':
        'Recent payments and open checkouts',
    'Refresh top-ups': 'Refresh top-ups',
    'No top-ups yet': 'No top-ups yet',
    'Your completed and open top-ups will appear here.':
        'Your completed and open top-ups will appear here.',
    'Remove this checkout?': 'Remove this checkout?',
    'This removes the checkout from your list and it cannot be reopened. If you have already sent funds or started an on-chain payment, do not remove it—your VPC may not be credited.':
        'This removes the checkout from your list and it cannot be reopened. If you have already sent funds or started an on-chain payment, do not remove it—your VPC may not be credited.',
    'Keep order': 'Keep order',
    'Remove order': 'Remove order',
    'Checkout removed': 'Checkout removed',
    'The open top-up was removed.': 'The open top-up was removed.',
    'Unable to remove checkout': 'Unable to remove checkout',
    'Remove checkout': 'Remove checkout',
    'Done': 'Done',
    'Resume': 'Resume',
    'Verify': 'Verify',
    'Crypto checkout details': 'Crypto checkout details',
    'Pay with @asset': 'Pay with @asset',
    '@coins Vamper Coins': '@coins Vamper Coins',
    'Order amount: @amount @asset': 'Order amount: @amount @asset',
    'Send exactly @amount @asset': 'Send exactly @amount @asset',
    'Copy exact amount': 'Copy exact amount',
    'Copy': 'Copy',
    'Recipient address': 'Recipient address',
    'Token mint': 'Token mint',
    'Valid for @time · exact amount required':
        'Valid for @time · exact amount required',
    'Expired · verify only if already paid before expiry':
        'Expired · verify only if already paid before expiry',
    'This is an existing checkout. If you already sent the payment, do not send it again; enter the original transaction signature below.':
        'This is an existing checkout. If you already sent the payment, do not send it again; enter the original transaction signature below.',
    'Order quote: 1 SOL = @price USD': 'Order quote: 1 SOL = @price USD',
    'ORDER EXPIRED: Do not send funds now. If you already paid before expiry, paste that transaction signature to verify it.':
        'ORDER EXPIRED: Do not send funds now. If you already paid before expiry, paste that transaction signature to verify it.',
    'TESTNET ONLY: Test tokens have no real value. Never send mainnet funds.':
        'TESTNET ONLY: Test tokens have no real value. Never send mainnet funds.',
    'Send only @asset on this network. SOL is also needed for network fees. Transfers are usually irreversible.':
        'Send only @asset on this network. SOL is also needed for network fees. Transfers are usually irreversible.',
    'Send only @asset on this network. POL is also needed for network fees. Transfers are usually irreversible.':
        'Send only @asset on this network. POL is also needed for network fees. Transfers are usually irreversible.',
    'Solana transaction signature': 'Solana transaction signature',
    'Transaction hash': 'Transaction hash',
    'Base58 signature': 'Base58 signature',
    'After sending, paste the transaction signature here. Coins are added only after the server verifies the finalized transfer.':
        'After sending, paste the transaction signature here. Coins are added only after the server verifies the finalized transfer.',
    'Only transactions sent before this order expired can be verified and credited.':
        'Only transactions sent before this order expired can be verified and credited.',
    'Checking with the network. Please do not send the payment again.':
        'Checking with the network. Please do not send the payment again.',
    'Close': 'Close',
    'Enter the full transaction signature from your wallet.':
        'Enter the full transaction signature from your wallet.',
    'Verify payment': 'Verify payment',
    'Payment is still confirming.': 'Payment is still confirming.',
    'The network has not finalized this transaction yet. Keep this signature and try again shortly.':
        'The network has not finalized this transaction yet. Keep this signature and try again shortly.',
    'The network is temporarily unavailable. Retrying verification (@attempt/@max). Do not send the payment again.':
        'The network is temporarily unavailable. Retrying verification (@attempt/@max). Do not send the payment again.',
    '@status Automatically checking again (@attempt/@max). Do not send the payment again.':
        '@status Automatically checking again (@attempt/@max). Do not send the payment again.',
    'Payment is still confirming (@confirmations/@required). Keep this signature and try again shortly.':
        'Payment is still confirming (@confirmations/@required). Keep this signature and try again shortly.',
    'Payment verified and credited. The balance is @balance coins, but the app could not save it locally. Reopen the wallet to refresh.':
        'Payment verified and credited. The balance is @balance coins, but the app could not save it locally. Reopen the wallet to refresh.',
    'This payment was already processed. Your balance is @balance coins.':
        'This payment was already processed. Your balance is @balance coins.',
    'Payment verified! @coins coins were added. Your balance is now @balance.':
        'Payment verified! @coins coins were added. Your balance is now @balance.',
    'The server returned an unexpected payment status. You can retry verification with this signature.':
        'The server returned an unexpected payment status. You can retry verification with this signature.',
    '@message\nIf you retry, use the same signature; do not send the payment again.':
        '@message\nIf you retry, use the same signature; do not send the payment again.',
    '@message Automatic checks have paused; you can verify again shortly with the same signature.':
        '@message Automatic checks have paused; you can verify again shortly with the same signature.',
    '@hours hours': '@hours hours',
    '@hours hours @minutes minutes': '@hours hours @minutes minutes',
    '@minutes minutes': '@minutes minutes',
    '@network · Credited@time': '@network · Credited@time',
    '@network · Expired — verify only if already paid':
        '@network · Expired — verify only if already paid',
    '@network · Expires in @time': '@network · Expires in @time',
    '@coins Coins': '@coins Coins',
    'Starter Pack': 'Starter Pack',
    'Popular Pack': 'Popular Pack',
    'Best Value': 'Best Value',
    'VIP Master': 'VIP Master',
    'POPULAR': 'POPULAR',
    'Open Avatar & Frame Store 🛍️': 'Open Avatar & Frame Store 🛍️',
    'Visit Avatar & Frame Store 💎': 'Visit Avatar & Frame Store 💎',
    'Crypto top-ups are not available yet. Please try again later.':
        'Crypto top-ups are not available yet. Please try again later.',
    'Send only the exact asset and amount shown at checkout, using the displayed network and recipient.':
        'Send only the exact asset and amount shown at checkout, using the displayed network and recipient.',
    'TESTNET ONLY: Test tokens have no real value. Use the selected test network only; never send mainnet funds.':
        'TESTNET ONLY: Test tokens have no real value. Use the selected test network only; never send mainnet funds.',
    'Mainnet price references only. Testnet tokens have no real market value.':
        'Mainnet price references only. Testnet tokens have no real market value.',
    'Reference prices. A SOL checkout locks its quote when the order is created.':
        'Reference prices. A SOL checkout locks its quote when the order is created.',
    'Updated @time': 'Updated @time',
    'Watch a video, earn VPC': 'Watch a video, earn VPC',
    'Test ad · no VPC is credited': 'Test ad · no VPC is credited',
    '@coins Vamper Coins per completed ad':
        '@coins Vamper Coins per completed ad',
    'Completed today: @count videos · No daily limit':
        'Completed today: @count videos · No daily limit',
    'Today: @used/@limit videos · @remaining remaining':
        'Today: @used/@limit videos · @remaining remaining',
    'Rewarded videos are available in the Android and iOS apps.':
        'Rewarded videos are available in the Android and iOS apps.',
    'Loading / verifying ad…': 'Loading / verifying ad…',
    'Daily limit reached': 'Daily limit reached',
    'Watch video': 'Watch video',
    'Reward received!': 'Reward received!',
    'New balance: @balance VPC': 'New balance: @balance VPC',
    'Great!': 'Great!',
    'You have reached today’s video limit. Please come back tomorrow.':
        'You have reached today’s video limit. Please come back tomorrow.',
    'Could not start the rewarded ad.': 'Could not start the rewarded ad.',
    'The reward session is invalid.': 'The reward session is invalid.',
    'Rewarded ads are not configured for this device.':
        'Rewarded ads are not configured for this device.',
    'The video ad is not available right now. Please try again later.':
        'The video ad is not available right now. Please try again later.',
    'Test ad completed. Test ads do not add Vamper Coins.':
        'Test ad completed. Test ads do not add Vamper Coins.',
    'Ad finished. Waiting for the verified VPC reward…':
        'Ad finished. Waiting for the verified VPC reward…',
    'Unable to show the video ad. Please try again.':
        'Unable to show the video ad. Please try again.',
    'You earned @coins Vamper Coins!': 'You earned @coins Vamper Coins!',
    'You have reached today’s rewarded video limit. No VPC was added.':
        'You have reached today’s rewarded video limit. No VPC was added.',
    'This reward session expired. No VPC was added; please try again.':
        'This reward session expired. No VPC was added; please try again.',
    'Your ad was completed. The VPC reward is still being verified; reopen Coin Store shortly to refresh your balance.':
        'Your ad was completed. The VPC reward is still being verified; reopen Coin Store shortly to refresh your balance.',
    'Top Up': 'Top Up',
    'Item Store 🛍️': 'Item Store 🛍️',
    'Frames 🖼️': 'Frames 🖼️',
    'Avatars 👤': 'Avatars 👤',
    'Insufficient Coins 🪙': 'Insufficient Coins 🪙',
    'You need @price VPC coins to buy "@item". Your current balance is @balance coins.':
        'You need @price VPC coins to buy "@item". Your current balance is @balance coins.',
    'Recharge Coins': 'Recharge Coins',
    'Get Free Item 🎁': 'Get Free Item 🎁',
    'Purchase Item 🛍️': 'Purchase Item 🛍️',
    'Claim "@item" for FREE?': 'Claim "@item" for FREE?',
    'Buy "@item" for @price VPC coins?': 'Buy "@item" for @price VPC coins?',
    'Claim Now': 'Claim Now',
    'Confirm Purchase': 'Confirm Purchase',
    'Acquired! 🎉': 'Acquired! 🎉',
    'You got @item. Equipping now...': 'You got @item. Equipping now...',
    'Purchase failed': 'Purchase failed',
    'Equipped! ⚡': 'Equipped! ⚡',
    'Item equipped successfully': 'Item equipped successfully',
    'Could not equip item': 'Could not equip item',
    'Could not equip this item': 'Could not equip this item',
    'Item Store': 'Item Store',
    'No items in this category yet': 'No items in this category yet',
    'FREE 🎉': 'FREE 🎉',
    'Equipped ⚡': 'Equipped ⚡',
    'Equip ⚡': 'Equip ⚡',
    'Get Free': 'Get Free',
    'Buy': 'Buy',
    'Polygon PoS': 'Polygon PoS',
    'Polygon PoS Amoy (testnet)': 'Polygon PoS Amoy (testnet)',
    'Solana Mainnet': 'Solana Mainnet',
    'Solana Devnet (testnet)': 'Solana Devnet (testnet)',
    'USDC - Polygon PoS': 'USDC - Polygon PoS',
    'USDC - Polygon PoS Amoy (testnet)':
        'USDC - Polygon PoS Amoy (testnet)',
    'Vamper Coins': 'Vamper Coins',
    'Could not load more top-ups: @error': 'Could not load more top-ups: @error',
    'Could not load top-ups: @error': 'Could not load top-ups: @error',
    'Could not load payment settings: @error':
        'Could not load payment settings: @error',
    'Live market prices unavailable: @error':
        'Live market prices unavailable: @error',
    'Could not refresh prices: @error': 'Could not refresh prices: @error',
    'Retry': 'Retry',
    'Error': 'Error',
    'unknown': 'unknown',
    'Just now': 'Just now',
    '@value m ago': '@value m ago',
    '@value h ago': '@value h ago',
    'Yesterday': 'Yesterday',
    '@value d ago': '@value d ago',
    '+@coins Vamper Coins': '+@coins Vamper Coins',
    '@balance VPC Coins': '@balance VPC Coins',
    '@network (Chain ID @id)': '@network (Chain ID @id)',
  };

  static const _walletVietnamese = {
    'Coin Store': 'Cửa hàng xu',
    'YOUR VPC BALANCE': 'SỐ DƯ VPC CỦA BẠN',
    'Choose your coins': 'Chọn gói xu',
    'Pick a package that suits you': 'Chọn gói phù hợp với bạn',
    'Payment method': 'Phương thức thanh toán',
    'Market prices': 'Giá thị trường',
    'Current market prices are unavailable.': 'Hiện không có giá thị trường.',
    'Refresh market prices': 'Làm mới giá thị trường',
    'My top-ups': 'Lịch sử nạp xu',
    'Top-up history': 'Lịch sử nạp xu',
    'Recent payments and open checkouts': 'Các khoản thanh toán gần đây và đơn nạp đang mở',
    'Refresh top-ups': 'Làm mới lịch sử nạp',
    'No top-ups yet': 'Chưa có giao dịch nạp xu',
    'Your completed and open top-ups will appear here.':
        'Các giao dịch nạp đã hoàn tất và đang mở sẽ hiển thị tại đây.',
    'Remove this checkout?': 'Xóa đơn nạp này?',
    'This removes the checkout from your list and it cannot be reopened. If you have already sent funds or started an on-chain payment, do not remove it—your VPC may not be credited.':
        'Thao tác này sẽ xóa đơn nạp khỏi danh sách và không thể mở lại. Nếu bạn đã gửi tiền hoặc bắt đầu thanh toán trên blockchain, đừng xóa đơn vì VPC có thể không được cộng.',
    'Keep order': 'Giữ đơn',
    'Remove order': 'Xóa đơn',
    'Checkout removed': 'Đã xóa đơn nạp',
    'The open top-up was removed.': 'Đã xóa đơn nạp đang mở.',
    'Unable to remove checkout': 'Không thể xóa đơn nạp',
    'Remove checkout': 'Xóa đơn nạp',
    'Done': 'Hoàn tất',
    'Resume': 'Tiếp tục',
    'Verify': 'Xác minh',
    'Crypto checkout details': 'Thông tin thanh toán crypto',
    'Pay with @asset': 'Thanh toán bằng @asset',
    '@coins Vamper Coins': '@coins xu Vamper',
    'Order amount: @amount @asset': 'Số lượng đơn hàng: @amount @asset',
    'Send exactly @amount @asset': 'Gửi chính xác @amount @asset',
    'Copy exact amount': 'Sao chép số lượng chính xác',
    'Copy': 'Sao chép',
    'Recipient address': 'Địa chỉ nhận',
    'Token mint': 'Địa chỉ mint token',
    'Valid for @time · exact amount required': 'Có hiệu lực @time · yêu cầu gửi đúng số lượng',
    'Expired · verify only if already paid before expiry':
        'Đã hết hạn · chỉ xác minh nếu đã thanh toán trước khi hết hạn',
    'This is an existing checkout. If you already sent the payment, do not send it again; enter the original transaction signature below.':
        'Đây là đơn thanh toán đã tạo trước đó. Nếu bạn đã gửi tiền, đừng gửi lại; hãy nhập mã giao dịch ban đầu bên dưới.',
    'Order quote: 1 SOL = @price USD': 'Tỷ giá đơn hàng: 1 SOL = @price USD',
    'ORDER EXPIRED: Do not send funds now. If you already paid before expiry, paste that transaction signature to verify it.':
        'ĐƠN ĐÃ HẾT HẠN: Không gửi tiền lúc này. Nếu đã thanh toán trước khi hết hạn, hãy dán mã giao dịch đó để xác minh.',
    'TESTNET ONLY: Test tokens have no real value. Never send mainnet funds.':
        'CHỈ DÙNG TESTNET: Token thử nghiệm không có giá trị thật. Tuyệt đối không gửi tiền mainnet.',
    'Send only @asset on this network. SOL is also needed for network fees. Transfers are usually irreversible.':
        'Chỉ gửi @asset trên mạng này. Bạn cũng cần SOL để trả phí mạng. Giao dịch thường không thể hoàn tác.',
    'Send only @asset on this network. POL is also needed for network fees. Transfers are usually irreversible.':
        'Chỉ gửi @asset trên mạng này. Bạn cũng cần POL để trả phí mạng. Giao dịch thường không thể hoàn tác.',
    'Solana transaction signature': 'Mã giao dịch Solana',
    'Transaction hash': 'Mã giao dịch',
    'Base58 signature': 'Chữ ký Base58',
    'After sending, paste the transaction signature here. Coins are added only after the server verifies the finalized transfer.':
        'Sau khi gửi, dán mã giao dịch vào đây. Xu chỉ được cộng sau khi máy chủ xác minh giao dịch đã hoàn tất.',
    'Only transactions sent before this order expired can be verified and credited.':
        'Chỉ giao dịch được gửi trước khi đơn hết hạn mới có thể xác minh và cộng xu.',
    'Checking with the network. Please do not send the payment again.':
        'Đang kiểm tra trên mạng blockchain. Vui lòng không gửi thanh toán lần nữa.',
    'Close': 'Đóng',
    'Enter the full transaction signature from your wallet.':
        'Nhập đầy đủ mã giao dịch từ ví của bạn.',
    'Verify payment': 'Xác minh thanh toán',
    'Payment is still confirming.': 'Giao dịch vẫn đang được xác nhận.',
    'The network has not finalized this transaction yet. Keep this signature and try again shortly.':
        'Mạng chưa hoàn tất giao dịch này. Hãy giữ mã giao dịch và thử lại sau ít phút.',
    'The network is temporarily unavailable. Retrying verification (@attempt/@max). Do not send the payment again.':
        'Mạng tạm thời không khả dụng. Đang thử xác minh lại (@attempt/@max). Đừng gửi thanh toán lần nữa.',
    '@status Automatically checking again (@attempt/@max). Do not send the payment again.':
        '@status Tự động kiểm tra lại (@attempt/@max). Đừng gửi thanh toán lần nữa.',
    'Payment is still confirming (@confirmations/@required). Keep this signature and try again shortly.':
        'Giao dịch vẫn đang xác nhận (@confirmations/@required). Hãy giữ mã này và thử lại sau ít phút.',
    'Payment verified and credited. The balance is @balance coins, but the app could not save it locally. Reopen the wallet to refresh.':
        'Đã xác minh thanh toán và cộng xu. Số dư là @balance xu nhưng ứng dụng chưa lưu được tại máy. Hãy mở lại ví để làm mới.',
    'This payment was already processed. Your balance is @balance coins.':
        'Thanh toán này đã được xử lý trước đó. Số dư của bạn là @balance xu.',
    'Payment verified! @coins coins were added. Your balance is now @balance.':
        'Đã xác minh thanh toán! Đã cộng @coins xu. Số dư hiện tại là @balance.',
    'The server returned an unexpected payment status. You can retry verification with this signature.':
        'Máy chủ trả về trạng thái thanh toán không mong đợi. Bạn có thể thử xác minh lại bằng mã giao dịch này.',
    '@message\nIf you retry, use the same signature; do not send the payment again.':
        '@message\nNếu thử lại, hãy dùng đúng mã giao dịch này; không gửi thanh toán lần nữa.',
    '@message Automatic checks have paused; you can verify again shortly with the same signature.':
        '@message Đã tạm dừng kiểm tra tự động; bạn có thể xác minh lại sau bằng cùng mã giao dịch.',
    '@hours hours': '@hours giờ',
    '@hours hours @minutes minutes': '@hours giờ @minutes phút',
    '@minutes minutes': '@minutes phút',
    '@network · Credited@time': '@network · Đã cộng xu@time',
    '@network · Expired — verify only if already paid':
        '@network · Đã hết hạn — chỉ xác minh nếu đã thanh toán',
    '@network · Expires in @time': '@network · Hết hạn sau @time',
    '@coins Coins': '@coins xu',
    'Starter Pack': 'Gói Khởi đầu',
    'Popular Pack': 'Gói Phổ biến',
    'Best Value': 'Gói Tiết kiệm nhất',
    'VIP Master': 'Gói VIP Master',
    'POPULAR': 'PHỔ BIẾN',
    'Open Avatar & Frame Store 🛍️': 'Mở cửa hàng Avatar & Khung 🛍️',
    'Visit Avatar & Frame Store 💎': 'Đến cửa hàng Avatar & Khung 💎',
    'Crypto top-ups are not available yet. Please try again later.':
        'Nạp crypto hiện chưa khả dụng. Vui lòng thử lại sau.',
    'Send only the exact asset and amount shown at checkout, using the displayed network and recipient.':
        'Chỉ gửi đúng loại tài sản và số lượng hiển thị khi thanh toán, qua đúng mạng và địa chỉ nhận.',
    'TESTNET ONLY: Test tokens have no real value. Use the selected test network only; never send mainnet funds.':
        'CHỈ DÙNG TESTNET: Token thử nghiệm không có giá trị thật. Chỉ dùng mạng thử nghiệm đã chọn; không gửi tiền mainnet.',
    'Mainnet price references only. Testnet tokens have no real market value.':
        'Chỉ tham khảo giá mainnet. Token testnet không có giá trị thị trường thực.',
    'Reference prices. A SOL checkout locks its quote when the order is created.':
        'Giá chỉ mang tính tham khảo. Đơn SOL cố định tỷ giá tại thời điểm tạo đơn.',
    'Updated @time': 'Cập nhật lúc @time',
    'Watch a video, earn VPC': 'Xem video, nhận VPC',
    'Test ad · no VPC is credited': 'Quảng cáo thử nghiệm · không được cộng VPC',
    '@coins Vamper Coins per completed ad': 'Mỗi quảng cáo hoàn tất nhận @coins xu Vamper',
    'Completed today: @count videos · No daily limit':
        'Đã xem hôm nay: @count video · Không giới hạn',
    'Today: @used/@limit videos · @remaining remaining':
        'Hôm nay: @used/@limit video · Còn @remaining lượt',
    'Rewarded videos are available in the Android and iOS apps.':
        'Video nhận thưởng chỉ có trong ứng dụng Android và iOS.',
    'Loading / verifying ad…': 'Đang tải / xác minh quảng cáo…',
    'Daily limit reached': 'Đã đạt giới hạn hôm nay',
    'Watch video': 'Xem video',
    'Reward received!': 'Đã nhận thưởng!',
    'New balance: @balance VPC': 'Số dư mới: @balance VPC',
    'Great!': 'Tuyệt!',
    'You have reached today’s video limit. Please come back tomorrow.':
        'Bạn đã đạt giới hạn video hôm nay. Vui lòng quay lại vào ngày mai.',
    'Could not start the rewarded ad.': 'Không thể bắt đầu quảng cáo nhận thưởng.',
    'The reward session is invalid.': 'Phiên nhận thưởng không hợp lệ.',
    'Rewarded ads are not configured for this device.':
        'Quảng cáo nhận thưởng chưa được cấu hình cho thiết bị này.',
    'The video ad is not available right now. Please try again later.':
        'Hiện không có quảng cáo video. Vui lòng thử lại sau.',
    'Test ad completed. Test ads do not add Vamper Coins.':
        'Đã xem xong quảng cáo thử nghiệm. Quảng cáo thử không cộng xu Vamper.',
    'Ad finished. Waiting for the verified VPC reward…':
        'Đã xem xong quảng cáo. Đang chờ xác minh phần thưởng VPC…',
    'Unable to show the video ad. Please try again.':
        'Không thể phát quảng cáo video. Vui lòng thử lại.',
    'You earned @coins Vamper Coins!': 'Bạn nhận được @coins xu Vamper!',
    'You have reached today’s rewarded video limit. No VPC was added.':
        'Bạn đã đạt giới hạn video nhận thưởng hôm nay. Chưa có VPC được cộng.',
    'This reward session expired. No VPC was added; please try again.':
        'Phiên nhận thưởng đã hết hạn. Chưa có VPC được cộng; vui lòng thử lại.',
    'Your ad was completed. The VPC reward is still being verified; reopen Coin Store shortly to refresh your balance.':
        'Bạn đã xem xong quảng cáo. Phần thưởng VPC vẫn đang được xác minh; hãy mở lại Cửa hàng xu sau ít phút để làm mới số dư.',
    'Top Up': 'Nạp xu',
    'Item Store 🛍️': 'Cửa hàng vật phẩm 🛍️',
    'Frames 🖼️': 'Khung 🖼️',
    'Avatars 👤': 'Avatar 👤',
    'Insufficient Coins 🪙': 'Không đủ xu 🪙',
    'You need @price VPC coins to buy "@item". Your current balance is @balance coins.':
        'Bạn cần @price xu VPC để mua "@item". Số dư hiện tại là @balance xu.',
    'Recharge Coins': 'Nạp xu',
    'Get Free Item 🎁': 'Nhận vật phẩm miễn phí 🎁',
    'Purchase Item 🛍️': 'Mua vật phẩm 🛍️',
    'Claim "@item" for FREE?': 'Nhận "@item" MIỄN PHÍ?',
    'Buy "@item" for @price VPC coins?': 'Mua "@item" với @price xu VPC?',
    'Claim Now': 'Nhận ngay',
    'Confirm Purchase': 'Xác nhận mua',
    'Acquired! 🎉': 'Đã nhận! 🎉',
    'You got @item. Equipping now...': 'Bạn đã nhận @item. Đang trang bị...',
    'Purchase failed': 'Mua thất bại',
    'Equipped! ⚡': 'Đã trang bị! ⚡',
    'Item equipped successfully': 'Đã trang bị vật phẩm',
    'Could not equip item': 'Không thể trang bị vật phẩm',
    'Could not equip this item': 'Không thể trang bị vật phẩm này',
    'Item Store': 'Cửa hàng vật phẩm',
    'No items in this category yet': 'Chưa có vật phẩm nào trong danh mục này',
    'FREE 🎉': 'MIỄN PHÍ 🎉',
    'Equipped ⚡': 'Đang trang bị ⚡',
    'Equip ⚡': 'Trang bị ⚡',
    'Get Free': 'Nhận miễn phí',
    'Buy': 'Mua',
    'Polygon PoS': 'Polygon PoS',
    'Polygon PoS Amoy (testnet)': 'Polygon PoS Amoy (mạng thử nghiệm)',
    'Solana Mainnet': 'Solana Mainnet',
    'Solana Devnet (testnet)': 'Solana Devnet (mạng thử nghiệm)',
    'USDC - Polygon PoS': 'USDC - Polygon PoS',
    'USDC - Polygon PoS Amoy (testnet)':
        'USDC - Polygon PoS Amoy (mạng thử nghiệm)',
    'Vamper Coins': 'Xu Vamper',
    'Could not load more top-ups: @error':
        'Không thể tải thêm giao dịch nạp: @error',
    'Could not load top-ups: @error': 'Không thể tải giao dịch nạp: @error',
    'Could not load payment settings: @error':
        'Không thể tải cài đặt thanh toán: @error',
    'Live market prices unavailable: @error':
        'Không thể tải giá thị trường trực tiếp: @error',
    'Could not refresh prices: @error': 'Không thể làm mới giá: @error',
    'Retry': 'Thử lại',
    'Error': 'Lỗi',
    'unknown': 'không rõ',
    'Just now': 'Vừa xong',
    '@value m ago': '@value phút trước',
    '@value h ago': '@value giờ trước',
    'Yesterday': 'Hôm qua',
    '@value d ago': '@value ngày trước',
    '+@coins Vamper Coins': '+@coins xu Vamper',
    '@balance VPC Coins': '@balance xu VPC',
    '@network (Chain ID @id)': '@network (Mã chuỗi @id)',
  };

  static const _walletChinese = {
    'Coin Store': '金币商店',
    'YOUR VPC BALANCE': '你的 VPC 余额',
    'Choose your coins': '选择金币套餐',
    'Pick a package that suits you': '选择适合你的套餐',
    'Payment method': '支付方式',
    'Market prices': '市场价格',
    'Current market prices are unavailable.': '当前无法获取市场价格。',
    'Refresh market prices': '刷新市场价格',
    'My top-ups': '我的充值',
    'Top-up history': '充值记录',
    'Recent payments and open checkouts': '最近付款和未完成的订单',
    'Refresh top-ups': '刷新充值记录',
    'No top-ups yet': '暂无充值记录',
    'Your completed and open top-ups will appear here.':
        '已完成和未完成的充值会显示在这里。',
    'Remove this checkout?': '删除此充值订单？',
    'This removes the checkout from your list and it cannot be reopened. If you have already sent funds or started an on-chain payment, do not remove it—your VPC may not be credited.':
        '此操作会从列表中移除订单，且无法重新打开。如果你已转账或开始链上付款，请勿删除，否则可能无法到账 VPC。',
    'Keep order': '保留订单',
    'Remove order': '删除订单',
    'Checkout removed': '订单已删除',
    'The open top-up was removed.': '未完成的充值订单已删除。',
    'Unable to remove checkout': '无法删除订单',
    'Remove checkout': '删除订单',
    'Done': '完成',
    'Resume': '继续',
    'Verify': '验证',
    'Crypto checkout details': '加密货币支付详情',
    'Pay with @asset': '使用 @asset 支付',
    '@coins Vamper Coins': '@coins Vamper 金币',
    'Order amount: @amount @asset': '订单金额：@amount @asset',
    'Send exactly @amount @asset': '请准确发送 @amount @asset',
    'Copy exact amount': '复制准确金额',
    'Copy': '复制',
    'Recipient address': '收款地址',
    'Token mint': '代币 Mint 地址',
    'Valid for @time · exact amount required': '有效期 @time · 必须发送准确金额',
    'Expired · verify only if already paid before expiry':
        '已过期 · 仅可验证过期前已完成的付款',
    'This is an existing checkout. If you already sent the payment, do not send it again; enter the original transaction signature below.':
        '这是已有的支付订单。如果已经付款，请勿重复转账；在下方输入原交易签名。',
    'Order quote: 1 SOL = @price USD': '订单报价：1 SOL = @price USD',
    'ORDER EXPIRED: Do not send funds now. If you already paid before expiry, paste that transaction signature to verify it.':
        '订单已过期：请勿再转账。如果你在过期前已付款，请粘贴交易签名进行验证。',
    'TESTNET ONLY: Test tokens have no real value. Never send mainnet funds.':
        '仅限测试网：测试代币没有实际价值。切勿发送主网资产。',
    'Send only @asset on this network. SOL is also needed for network fees. Transfers are usually irreversible.':
        '仅在此网络发送 @asset。支付网络手续费还需要 SOL。转账通常不可撤销。',
    'Send only @asset on this network. POL is also needed for network fees. Transfers are usually irreversible.':
        '仅在此网络发送 @asset。支付网络手续费还需要 POL。转账通常不可撤销。',
    'Solana transaction signature': 'Solana 交易签名',
    'Transaction hash': '交易哈希',
    'Base58 signature': 'Base58 签名',
    'After sending, paste the transaction signature here. Coins are added only after the server verifies the finalized transfer.':
        '转账后，请在此粘贴交易签名。服务器确认交易完成后才会发放金币。',
    'Only transactions sent before this order expired can be verified and credited.':
        '只有在订单过期前发送的交易才能验证并发放金币。',
    'Checking with the network. Please do not send the payment again.':
        '正在向区块链网络查询，请勿重复付款。',
    'Close': '关闭',
    'Enter the full transaction signature from your wallet.':
        '请输入钱包中的完整交易签名。',
    'Verify payment': '验证付款',
    'Payment is still confirming.': '交易仍在确认中。',
    'The network has not finalized this transaction yet. Keep this signature and try again shortly.':
        '网络尚未确认此交易。请保留签名并稍后重试。',
    'The network is temporarily unavailable. Retrying verification (@attempt/@max). Do not send the payment again.':
        '网络暂时不可用，正在重试验证（@attempt/@max）。请勿重复付款。',
    '@status Automatically checking again (@attempt/@max). Do not send the payment again.':
        '@status 正在自动重试（@attempt/@max）。请勿重复付款。',
    'Payment is still confirming (@confirmations/@required). Keep this signature and try again shortly.':
        '交易仍在确认中（@confirmations/@required）。请保留签名并稍后重试。',
    'Payment verified and credited. The balance is @balance coins, but the app could not save it locally. Reopen the wallet to refresh.':
        '付款已验证并到账。余额为 @balance，但应用未能保存本地数据。请重新打开钱包刷新。',
    'This payment was already processed. Your balance is @balance coins.':
        '此付款已处理。你的余额为 @balance。',
    'Payment verified! @coins coins were added. Your balance is now @balance.':
        '付款已验证！已到账 @coins 金币，当前余额为 @balance。',
    'The server returned an unexpected payment status. You can retry verification with this signature.':
        '服务器返回了意外的付款状态。你可以使用此签名重新验证。',
    '@message\nIf you retry, use the same signature; do not send the payment again.':
        '@message\n如果重试，请使用相同签名；不要再次付款。',
    '@message Automatic checks have paused; you can verify again shortly with the same signature.':
        '@message 自动检查已暂停，你可以稍后使用相同签名再次验证。',
    '@hours hours': '@hours 小时',
    '@hours hours @minutes minutes': '@hours 小时 @minutes 分钟',
    '@minutes minutes': '@minutes 分钟',
    '@network · Credited@time': '@network · 已到账@time',
    '@network · Expired — verify only if already paid':
        '@network · 已过期 — 仅验证已付款订单',
    '@network · Expires in @time': '@network · @time 后过期',
    '@coins Coins': '@coins 金币',
    'Starter Pack': '入门套餐',
    'Popular Pack': '热门套餐',
    'Best Value': '超值套餐',
    'VIP Master': 'VIP 大师套餐',
    'POPULAR': '热门',
    'Open Avatar & Frame Store 🛍️': '打开头像和相框商店 🛍️',
    'Visit Avatar & Frame Store 💎': '前往头像和相框商店 💎',
    'Crypto top-ups are not available yet. Please try again later.':
        '加密货币充值暂不可用，请稍后重试。',
    'Send only the exact asset and amount shown at checkout, using the displayed network and recipient.':
        '请使用页面显示的网络和收款地址，发送指定资产和准确金额。',
    'TESTNET ONLY: Test tokens have no real value. Use the selected test network only; never send mainnet funds.':
        '仅限测试网：测试代币没有实际价值。仅使用所选测试网络，切勿发送主网资产。',
    'Mainnet price references only. Testnet tokens have no real market value.':
        '仅供参考主网价格。测试网代币没有实际市场价值。',
    'Reference prices. A SOL checkout locks its quote when the order is created.':
        '价格仅供参考。SOL 订单创建时会锁定报价。',
    'Updated @time': '更新时间：@time',
    'Watch a video, earn VPC': '观看视频赚取 VPC',
    'Test ad · no VPC is credited': '测试广告 · 不会发放 VPC',
    '@coins Vamper Coins per completed ad': '每完成一则广告可获得 @coins Vamper 金币',
    'Completed today: @count videos · No daily limit':
        '今日已完成：@count 个视频 · 不限次数',
    'Today: @used/@limit videos · @remaining remaining':
        '今日：@used/@limit 个视频 · 剩余 @remaining 次',
    'Rewarded videos are available in the Android and iOS apps.':
        '奖励视频仅在 Android 和 iOS 应用中提供。',
    'Loading / verifying ad…': '正在加载 / 验证广告…',
    'Daily limit reached': '已达到每日上限',
    'Watch video': '观看视频',
    'Reward received!': '奖励已到账！',
    'New balance: @balance VPC': '新余额：@balance VPC',
    'Great!': '太好了！',
    'You have reached today’s video limit. Please come back tomorrow.':
        '你已达到今日视频上限，请明天再来。',
    'Could not start the rewarded ad.': '无法启动奖励广告。',
    'The reward session is invalid.': '奖励会话无效。',
    'Rewarded ads are not configured for this device.':
        '此设备尚未配置奖励广告。',
    'The video ad is not available right now. Please try again later.':
        '目前没有可播放的广告，请稍后重试。',
    'Test ad completed. Test ads do not add Vamper Coins.':
        '测试广告已播放完毕。测试广告不会增加 Vamper 金币。',
    'Ad finished. Waiting for the verified VPC reward…':
        '广告已结束，正在等待 VPC 奖励验证…',
    'Unable to show the video ad. Please try again.':
        '无法播放视频广告，请重试。',
    'You earned @coins Vamper Coins!': '你获得了 @coins Vamper 金币！',
    'You have reached today’s rewarded video limit. No VPC was added.':
        '你已达到今日奖励视频上限，未发放 VPC。',
    'This reward session expired. No VPC was added; please try again.':
        '奖励会话已过期，未发放 VPC；请重试。',
    'Your ad was completed. The VPC reward is still being verified; reopen Coin Store shortly to refresh your balance.':
        '广告已播放完毕，VPC 奖励仍在验证中；请稍后重新打开金币商店刷新余额。',
    'Top Up': '充值',
    'Item Store 🛍️': '道具商店 🛍️',
    'Frames 🖼️': '相框 🖼️',
    'Avatars 👤': '头像 👤',
    'Insufficient Coins 🪙': '金币不足 🪙',
    'You need @price VPC coins to buy "@item". Your current balance is @balance coins.':
        '购买“@item”需要 @price VPC 金币，你当前余额为 @balance 金币。',
    'Recharge Coins': '充值金币',
    'Get Free Item 🎁': '领取免费道具 🎁',
    'Purchase Item 🛍️': '购买道具 🛍️',
    'Claim "@item" for FREE?': '免费领取“@item”？',
    'Buy "@item" for @price VPC coins?': '花费 @price VPC 金币购买“@item”？',
    'Claim Now': '立即领取',
    'Confirm Purchase': '确认购买',
    'Acquired! 🎉': '已获得！🎉',
    'You got @item. Equipping now...': '你获得了 @item，正在装备…',
    'Purchase failed': '购买失败',
    'Equipped! ⚡': '已装备！⚡',
    'Item equipped successfully': '道具已成功装备',
    'Could not equip item': '无法装备道具',
    'Could not equip this item': '无法装备此道具',
    'Item Store': '道具商店',
    'No items in this category yet': '此分类暂无道具',
    'FREE 🎉': '免费 🎉',
    'Equipped ⚡': '已装备 ⚡',
    'Equip ⚡': '装备 ⚡',
    'Get Free': '免费领取',
    'Buy': '购买',
    'Polygon PoS': 'Polygon PoS',
    'Polygon PoS Amoy (testnet)': 'Polygon PoS Amoy（测试网）',
    'Solana Mainnet': 'Solana 主网',
    'Solana Devnet (testnet)': 'Solana Devnet（测试网）',
    'USDC - Polygon PoS': 'USDC - Polygon PoS',
    'USDC - Polygon PoS Amoy (testnet)':
        'USDC - Polygon PoS Amoy（测试网）',
    'Vamper Coins': 'Vamper 金币',
    'Could not load more top-ups: @error': '无法加载更多充值记录：@error',
    'Could not load top-ups: @error': '无法加载充值记录：@error',
    'Could not load payment settings: @error': '无法加载支付设置：@error',
    'Live market prices unavailable: @error': '无法获取实时市场价格：@error',
    'Could not refresh prices: @error': '无法刷新价格：@error',
    'Retry': '重试',
    'Error': '错误',
    'unknown': '未知',
    'Just now': '刚刚',
    '@value m ago': '@value 分钟前',
    '@value h ago': '@value 小时前',
    'Yesterday': '昨天',
    '@value d ago': '@value 天前',
    '+@coins Vamper Coins': '+@coins Vamper 金币',
    '@balance VPC Coins': '@balance VPC 金币',
    '@network (Chain ID @id)': '@network（链 ID：@id）',
  };

  static const _walletFrench = {
    'Coin Store': 'Boutique de pièces',
    'YOUR VPC BALANCE': 'VOTRE SOLDE VPC',
    'Choose your coins': 'Choisissez vos pièces',
    'Pick a package that suits you': 'Choisissez une offre adaptée',
    'Payment method': 'Moyen de paiement',
    'Market prices': 'Cours du marché',
    'Current market prices are unavailable.': 'Les cours actuels sont indisponibles.',
    'Refresh market prices': 'Actualiser les cours',
    'My top-ups': 'Mes recharges',
    'Top-up history': 'Historique des recharges',
    'Recent payments and open checkouts': 'Paiements récents et commandes en cours',
    'Refresh top-ups': 'Actualiser les recharges',
    'No top-ups yet': 'Aucune recharge pour le moment',
    'Your completed and open top-ups will appear here.':
        'Vos recharges terminées et en cours apparaîtront ici.',
    'Remove this checkout?': 'Supprimer cette commande ?',
    'This removes the checkout from your list and it cannot be reopened. If you have already sent funds or started an on-chain payment, do not remove it—your VPC may not be credited.':
        'Cette action supprime la commande de votre liste et elle ne pourra pas être rouverte. Si vous avez déjà envoyé des fonds ou commencé un paiement sur la blockchain, ne la supprimez pas : vos VPC risquent de ne pas être crédités.',
    'Keep order': 'Conserver la commande',
    'Remove order': 'Supprimer la commande',
    'Checkout removed': 'Commande supprimée',
    'The open top-up was removed.': 'La recharge en cours a été supprimée.',
    'Unable to remove checkout': 'Impossible de supprimer la commande',
    'Remove checkout': 'Supprimer la commande',
    'Done': 'Terminé',
    'Resume': 'Reprendre',
    'Verify': 'Vérifier',
    'Crypto checkout details': 'Détails du paiement crypto',
    'Pay with @asset': 'Payer avec @asset',
    '@coins Vamper Coins': '@coins pièces Vamper',
    'Order amount: @amount @asset': 'Montant de la commande : @amount @asset',
    'Send exactly @amount @asset': 'Envoyez exactement @amount @asset',
    'Copy exact amount': 'Copier le montant exact',
    'Copy': 'Copier',
    'Recipient address': 'Adresse du destinataire',
    'Token mint': 'Adresse Mint du jeton',
    'Valid for @time · exact amount required': 'Valable @time · montant exact requis',
    'Expired · verify only if already paid before expiry':
        'Expirée · vérifiez uniquement si le paiement a précédé l’expiration',
    'This is an existing checkout. If you already sent the payment, do not send it again; enter the original transaction signature below.':
        'Cette commande existe déjà. Si vous avez déjà envoyé le paiement, ne recommencez pas ; saisissez ci-dessous la signature de la transaction initiale.',
    'Order quote: 1 SOL = @price USD': 'Cours de la commande : 1 SOL = @price USD',
    'ORDER EXPIRED: Do not send funds now. If you already paid before expiry, paste that transaction signature to verify it.':
        'COMMANDE EXPIRÉE : n’envoyez pas de fonds maintenant. Si vous avez payé avant l’expiration, collez la signature de transaction pour la vérifier.',
    'TESTNET ONLY: Test tokens have no real value. Never send mainnet funds.':
        'TESTNET UNIQUEMENT : les jetons de test n’ont aucune valeur réelle. N’envoyez jamais de fonds du mainnet.',
    'Send only @asset on this network. SOL is also needed for network fees. Transfers are usually irreversible.':
        'Envoyez uniquement @asset sur ce réseau. Du SOL est aussi nécessaire pour les frais. Les transferts sont généralement irréversibles.',
    'Send only @asset on this network. POL is also needed for network fees. Transfers are usually irreversible.':
        'Envoyez uniquement @asset sur ce réseau. Du POL est aussi nécessaire pour les frais. Les transferts sont généralement irréversibles.',
    'Solana transaction signature': 'Signature de transaction Solana',
    'Transaction hash': 'Hash de transaction',
    'Base58 signature': 'Signature Base58',
    'After sending, paste the transaction signature here. Coins are added only after the server verifies the finalized transfer.':
        'Après l’envoi, collez ici la signature de transaction. Les pièces ne sont ajoutées qu’après validation de la transaction par le serveur.',
    'Only transactions sent before this order expired can be verified and credited.':
        'Seules les transactions envoyées avant l’expiration peuvent être vérifiées et créditées.',
    'Checking with the network. Please do not send the payment again.':
        'Vérification auprès du réseau. Ne renvoyez pas le paiement.',
    'Close': 'Fermer',
    'Enter the full transaction signature from your wallet.':
        'Saisissez la signature complète de la transaction depuis votre portefeuille.',
    'Verify payment': 'Vérifier le paiement',
    'Payment is still confirming.': 'Le paiement est toujours en cours de confirmation.',
    'The network has not finalized this transaction yet. Keep this signature and try again shortly.':
        'Le réseau n’a pas encore finalisé cette transaction. Conservez la signature et réessayez bientôt.',
    'The network is temporarily unavailable. Retrying verification (@attempt/@max). Do not send the payment again.':
        'Le réseau est temporairement indisponible. Nouvelle tentative de vérification (@attempt/@max). Ne renvoyez pas le paiement.',
    '@status Automatically checking again (@attempt/@max). Do not send the payment again.':
        '@status Nouvelle vérification automatique (@attempt/@max). Ne renvoyez pas le paiement.',
    'Payment is still confirming (@confirmations/@required). Keep this signature and try again shortly.':
        'Le paiement est en cours de confirmation (@confirmations/@required). Conservez cette signature et réessayez bientôt.',
    'Payment verified and credited. The balance is @balance coins, but the app could not save it locally. Reopen the wallet to refresh.':
        'Paiement vérifié et crédité. Le solde est de @balance pièces, mais l’application n’a pas pu l’enregistrer localement. Rouvrez le portefeuille pour actualiser.',
    'This payment was already processed. Your balance is @balance coins.':
        'Ce paiement a déjà été traité. Votre solde est de @balance pièces.',
    'Payment verified! @coins coins were added. Your balance is now @balance.':
        'Paiement vérifié ! @coins pièces ont été ajoutées. Votre solde est maintenant de @balance.',
    'The server returned an unexpected payment status. You can retry verification with this signature.':
        'Le serveur a renvoyé un état de paiement inattendu. Vous pouvez réessayer la vérification avec cette signature.',
    '@message\nIf you retry, use the same signature; do not send the payment again.':
        '@message\nSi vous réessayez, utilisez la même signature ; ne renvoyez pas le paiement.',
    '@message Automatic checks have paused; you can verify again shortly with the same signature.':
        '@message Les vérifications automatiques sont en pause ; réessayez bientôt avec la même signature.',
    '@hours hours': '@hours h',
    '@hours hours @minutes minutes': '@hours h @minutes min',
    '@minutes minutes': '@minutes min',
    '@network · Credited@time': '@network · Crédité@time',
    '@network · Expired — verify only if already paid':
        '@network · Expirée — vérifiez uniquement si déjà payée',
    '@network · Expires in @time': '@network · Expire dans @time',
    '@coins Coins': '@coins pièces',
    'Starter Pack': 'Offre débutant',
    'Popular Pack': 'Offre populaire',
    'Best Value': 'Meilleure offre',
    'VIP Master': 'Offre VIP Master',
    'POPULAR': 'POPULAIRE',
    'Open Avatar & Frame Store 🛍️': 'Ouvrir la boutique d’avatars et de cadres 🛍️',
    'Visit Avatar & Frame Store 💎': 'Visiter la boutique d’avatars et de cadres 💎',
    'Crypto top-ups are not available yet. Please try again later.':
        'Les recharges crypto ne sont pas encore disponibles. Réessayez plus tard.',
    'Send only the exact asset and amount shown at checkout, using the displayed network and recipient.':
        'Envoyez uniquement l’actif et le montant exacts indiqués, sur le réseau et à l’adresse affichés.',
    'TESTNET ONLY: Test tokens have no real value. Use the selected test network only; never send mainnet funds.':
        'TESTNET UNIQUEMENT : les jetons de test n’ont aucune valeur réelle. Utilisez uniquement le réseau de test sélectionné.',
    'Mainnet price references only. Testnet tokens have no real market value.':
        'Prix indicatifs du mainnet uniquement. Les jetons testnet n’ont aucune valeur réelle.',
    'Reference prices. A SOL checkout locks its quote when the order is created.':
        'Prix indicatifs. Le cours d’une commande SOL est fixé à sa création.',
    'Updated @time': 'Mis à jour à @time',
    'Watch a video, earn VPC': 'Regardez une vidéo et gagnez des VPC',
    'Test ad · no VPC is credited': 'Publicité de test · aucun VPC ne sera crédité',
    '@coins Vamper Coins per completed ad':
        '@coins pièces Vamper par publicité terminée',
    'Completed today: @count videos · No daily limit':
        'Terminées aujourd’hui : @count vidéos · aucune limite quotidienne',
    'Today: @used/@limit videos · @remaining remaining':
        'Aujourd’hui : @used/@limit vidéos · @remaining restantes',
    'Rewarded videos are available in the Android and iOS apps.':
        'Les vidéos récompensées sont disponibles dans les applications Android et iOS.',
    'Loading / verifying ad…': 'Chargement / vérification de la publicité…',
    'Daily limit reached': 'Limite quotidienne atteinte',
    'Watch video': 'Regarder la vidéo',
    'Reward received!': 'Récompense reçue !',
    'New balance: @balance VPC': 'Nouveau solde : @balance VPC',
    'Great!': 'Super !',
    'You have reached today’s video limit. Please come back tomorrow.':
        'Vous avez atteint la limite de vidéos du jour. Revenez demain.',
    'Could not start the rewarded ad.': 'Impossible de lancer la publicité récompensée.',
    'The reward session is invalid.': 'La session de récompense est invalide.',
    'Rewarded ads are not configured for this device.':
        'Les publicités récompensées ne sont pas configurées sur cet appareil.',
    'The video ad is not available right now. Please try again later.':
        'La vidéo publicitaire est indisponible pour le moment. Réessayez plus tard.',
    'Test ad completed. Test ads do not add Vamper Coins.':
        'Publicité de test terminée. Les tests ne créditent pas de pièces Vamper.',
    'Ad finished. Waiting for the verified VPC reward…':
        'Publicité terminée. En attente de la validation de la récompense VPC…',
    'Unable to show the video ad. Please try again.':
        'Impossible de lancer la vidéo publicitaire. Réessayez.',
    'You earned @coins Vamper Coins!': 'Vous avez gagné @coins pièces Vamper !',
    'You have reached today’s rewarded video limit. No VPC was added.':
        'Vous avez atteint la limite quotidienne de vidéos récompensées. Aucun VPC n’a été ajouté.',
    'This reward session expired. No VPC was added; please try again.':
        'Cette session de récompense a expiré. Aucun VPC n’a été ajouté ; réessayez.',
    'Your ad was completed. The VPC reward is still being verified; reopen Coin Store shortly to refresh your balance.':
        'La publicité est terminée. La récompense VPC est en cours de vérification ; rouvrez bientôt la boutique pour actualiser votre solde.',
    'Top Up': 'Recharger',
    'Item Store 🛍️': 'Boutique d’articles 🛍️',
    'Frames 🖼️': 'Cadres 🖼️',
    'Avatars 👤': 'Avatars 👤',
    'Insufficient Coins 🪙': 'Pièces insuffisantes 🪙',
    'You need @price VPC coins to buy "@item". Your current balance is @balance coins.':
        'Il vous faut @price pièces VPC pour acheter « @item ». Votre solde actuel est de @balance pièces.',
    'Recharge Coins': 'Recharger les pièces',
    'Get Free Item 🎁': 'Obtenir un article gratuit 🎁',
    'Purchase Item 🛍️': 'Acheter l’article 🛍️',
    'Claim "@item" for FREE?': 'Obtenir « @item » GRATUITEMENT ?',
    'Buy "@item" for @price VPC coins?': 'Acheter « @item » pour @price pièces VPC ?',
    'Claim Now': 'Obtenir maintenant',
    'Confirm Purchase': 'Confirmer l’achat',
    'Acquired! 🎉': 'Obtenu ! 🎉',
    'You got @item. Equipping now...': 'Vous avez obtenu @item. Équipement en cours…',
    'Purchase failed': 'Échec de l’achat',
    'Equipped! ⚡': 'Équipé ! ⚡',
    'Item equipped successfully': 'Article équipé',
    'Could not equip item': 'Impossible d’équiper l’article',
    'Could not equip this item': 'Impossible d’équiper cet article',
    'Item Store': 'Boutique d’articles',
    'No items in this category yet': 'Aucun article dans cette catégorie pour le moment',
    'FREE 🎉': 'GRATUIT 🎉',
    'Equipped ⚡': 'Équipé ⚡',
    'Equip ⚡': 'Équiper ⚡',
    'Get Free': 'Obtenir gratuitement',
    'Buy': 'Acheter',
    'Polygon PoS': 'Polygon PoS',
    'Polygon PoS Amoy (testnet)': 'Polygon PoS Amoy (testnet)',
    'Solana Mainnet': 'Solana Mainnet',
    'Solana Devnet (testnet)': 'Solana Devnet (testnet)',
    'USDC - Polygon PoS': 'USDC - Polygon PoS',
    'USDC - Polygon PoS Amoy (testnet)':
        'USDC - Polygon PoS Amoy (testnet)',
    'Vamper Coins': 'Pièces Vamper',
    'Could not load more top-ups: @error':
        'Impossible de charger d’autres recharges : @error',
    'Could not load top-ups: @error': 'Impossible de charger les recharges : @error',
    'Could not load payment settings: @error':
        'Impossible de charger les paramètres de paiement : @error',
    'Live market prices unavailable: @error':
        'Cours en direct indisponibles : @error',
    'Could not refresh prices: @error': 'Impossible d’actualiser les cours : @error',
    'Retry': 'Réessayer',
    'Error': 'Erreur',
    'unknown': 'inconnu',
    'Just now': 'À l’instant',
    '@value m ago': 'Il y a @value min',
    '@value h ago': 'Il y a @value h',
    'Yesterday': 'Hier',
    '@value d ago': 'Il y a @value j',
    '+@coins Vamper Coins': '+@coins pièces Vamper',
    '@balance VPC Coins': '@balance pièces VPC',
    '@network (Chain ID @id)': '@network (ID de chaîne @id)',
  };

  @override
  Map<String, Map<String, String>> get keys => {
    'en_US': {..._english, ..._walletEnglish},
    'vi_VN': {..._vietnamese, ..._walletVietnamese},
    'zh_CN': {..._chinese, ..._walletChinese},
    'fr_FR': {..._french, ..._walletFrench},
  };
}
