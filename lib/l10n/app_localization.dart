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
    'Remove temporary app data': 'Remove temporary app data',
    'Name, bio, interests, photo': 'Name, bio, interests, photo',
    'Change password': 'Change password',
    'Update your login password': 'Update your login password',
    'Blocked users': 'Blocked users',
    'Manage your block list': 'Manage your block list',
    'Private profile': 'Private profile',
    'Only approved people can view your profile':
        'Only approved people can view your profile',
    'Show online status': 'Show online status',
    'Let others see when you are active': 'Let others see when you are active',
    'Show in search results': 'Show in search results',
    'Allow others to discover your profile':
        'Allow others to discover your profile',
    'Allow direct messages': 'Allow direct messages',
    'Let users message you without match': 'Let users message you without match',
    'Push notifications': 'Push notifications',
    'Alerts for likes, messages and party updates':
        'Alerts for likes, messages and party updates',
    'Match alerts': 'Match alerts',
    'New likes, matches and reactions': 'New likes, matches and reactions',
    'Party reminders': 'Party reminders',
    'Upcoming party and event notifications':
        'Upcoming party and event notifications',
    'Two-factor authentication': 'Two-factor authentication',
    'Add an extra layer of security': 'Add an extra layer of security',
    'This feature will be enabled in the next security update.':
        'This feature will be enabled in the next security update.',
    'Active sessions': 'Active sessions',
    'Review devices logged into your account':
        'Review devices logged into your account',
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
    'Music playback unavailable': 'Music playback unavailable',
    'Party music is currently available on Android only.':
        'Party music is currently available on Android only.',
    'Share audio with the Party?': 'Share audio with the Party?',
    'Vamper will share your screen and device audio so everyone can hear this file. Anything visible in the shared screen may be seen by Party participants. Only play audio you have permission to share.':
        'Vamper will share your screen and device audio so everyone can hear this file. Anything visible in the shared screen may be seen by Party participants. Only play audio you have permission to share.',
    'Continue': 'Continue',
    'The selected audio file could not be opened.':
        'The selected audio file could not be opened.',
    'The audio filename must be 1–160 characters.':
        'The audio filename must be 1–160 characters.',
    'Choose an audio file smaller than 100 MB.':
        'Choose an audio file smaller than 100 MB.',
    'Unable to play music': 'Unable to play music',
    'Music playback failed': 'Music playback failed',
    'Unable to control music': 'Unable to control music',
    'Start screen sharing before resuming the music.':
        'Start screen sharing before resuming the music.',
    'Music stopped locally': 'Music stopped locally',
    'The Party could not be notified that playback stopped.':
        'The Party could not be notified that playback stopped.',
    'Music paused locally': 'Music paused locally',
    'The Party could not be notified that playback paused.':
        'The Party could not be notified that playback paused.',
    'Now playing': 'Now playing',
    'Music paused': 'Music paused',
    'Choosing…': 'Choosing…',
    'Play Music': 'Play Music',
    'Pause': 'Pause',
    'Resume': 'Resume',
    'Stop Music': 'Stop Music',
    'Music sharing is currently Android only.':
        'Music sharing is currently Android only.',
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
    'Remove temporary app data': 'Xóa dữ liệu tạm thời của ứng dụng',
    'Name, bio, interests, photo': 'Tên, tiểu sử, sở thích, ảnh',
    'Change password': 'Đổi mật khẩu',
    'Update your login password': 'Cập nhật mật khẩu đăng nhập',
    'Blocked users': 'Người dùng đã chặn',
    'Manage your block list': 'Quản lý danh sách chặn',
    'Private profile': 'Hồ sơ riêng tư',
    'Only approved people can view your profile':
        'Chỉ người được chấp thuận mới xem được hồ sơ của bạn',
    'Show online status': 'Hiển thị trạng thái trực tuyến',
    'Let others see when you are active': 'Cho người khác biết khi bạn đang hoạt động',
    'Show in search results': 'Hiển thị trong kết quả tìm kiếm',
    'Allow others to discover your profile': 'Cho phép người khác tìm thấy hồ sơ của bạn',
    'Allow direct messages': 'Cho phép tin nhắn trực tiếp',
    'Let users message you without match': 'Cho phép nhắn tin dù chưa kết đôi',
    'Push notifications': 'Thông báo đẩy',
    'Alerts for likes, messages and party updates':
        'Thông báo về lượt thích, tin nhắn và cập nhật phòng tiệc',
    'Match alerts': 'Thông báo kết đôi',
    'New likes, matches and reactions': 'Lượt thích, kết đôi và cảm xúc mới',
    'Party reminders': 'Nhắc nhở phòng tiệc',
    'Upcoming party and event notifications': 'Thông báo phòng tiệc và sự kiện sắp tới',
    'Two-factor authentication': 'Xác thực hai yếu tố',
    'Add an extra layer of security': 'Tăng thêm một lớp bảo mật',
    'This feature will be enabled in the next security update.':
        'Tính năng này sẽ được bật trong bản cập nhật bảo mật tiếp theo.',
    'Active sessions': 'Phiên đăng nhập đang hoạt động',
    'Review devices logged into your account': 'Xem các thiết bị đã đăng nhập tài khoản',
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
    'Music playback unavailable': 'Không thể phát nhạc',
    'Party music is currently available on Android only.':
        'Hiện tại chỉ hỗ trợ phát nhạc trong phòng Party trên Android.',
    'Share audio with the Party?': 'Chia sẻ âm thanh với phòng Party?',
    'Vamper will share your screen and device audio so everyone can hear this file. Anything visible in the shared screen may be seen by Party participants. Only play audio you have permission to share.':
        'Vamper sẽ chia sẻ màn hình và âm thanh thiết bị để mọi người nghe được tệp này. Người tham gia phòng Party có thể nhìn thấy nội dung trên màn hình đang chia sẻ. Chỉ phát âm thanh mà bạn có quyền chia sẻ.',
    'Continue': 'Tiếp tục',
    'The selected audio file could not be opened.':
        'Không thể mở tệp âm thanh đã chọn.',
    'The audio filename must be 1–160 characters.':
        'Tên tệp âm thanh phải dài từ 1 đến 160 ký tự.',
    'Choose an audio file smaller than 100 MB.':
        'Hãy chọn tệp âm thanh nhỏ hơn 100 MB.',
    'Unable to play music': 'Không thể phát nhạc',
    'Music playback failed': 'Phát nhạc thất bại',
    'Unable to control music': 'Không thể điều khiển nhạc',
    'Start screen sharing before resuming the music.':
        'Hãy bắt đầu chia sẻ màn hình trước khi phát nhạc trở lại.',
    'Music stopped locally': 'Đã dừng nhạc trên thiết bị',
    'The Party could not be notified that playback stopped.':
        'Không thể thông báo cho phòng Party rằng nhạc đã dừng.',
    'Music paused locally': 'Đã tạm dừng nhạc trên thiết bị',
    'The Party could not be notified that playback paused.':
        'Không thể thông báo cho phòng Party rằng nhạc đã tạm dừng.',
    'Now playing': 'Đang phát',
    'Music paused': 'Nhạc đã tạm dừng',
    'Choosing…': 'Đang chọn…',
    'Play Music': 'Phát nhạc',
    'Pause': 'Tạm dừng',
    'Resume': 'Phát tiếp',
    'Stop Music': 'Dừng nhạc',
    'Music sharing is currently Android only.':
        'Hiện tại chỉ hỗ trợ chia sẻ nhạc trên Android.',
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
    'Remove temporary app data': '删除应用临时数据',
    'Name, bio, interests, photo': '姓名、简介、兴趣和照片',
    'Change password': '修改密码',
    'Update your login password': '更新登录密码',
    'Blocked users': '已屏蔽用户',
    'Manage your block list': '管理屏蔽列表',
    'Private profile': '私密个人资料',
    'Only approved people can view your profile': '仅获准用户可以查看你的个人资料',
    'Show online status': '显示在线状态',
    'Let others see when you are active': '让其他人看到你的在线状态',
    'Show in search results': '显示在搜索结果中',
    'Allow others to discover your profile': '允许其他人发现你的个人资料',
    'Allow direct messages': '允许私信',
    'Let users message you without match': '允许未配对用户给你发消息',
    'Push notifications': '推送通知',
    'Alerts for likes, messages and party updates': '点赞、消息和派对更新提醒',
    'Match alerts': '配对提醒',
    'New likes, matches and reactions': '新的点赞、配对和互动',
    'Party reminders': '派对提醒',
    'Upcoming party and event notifications': '即将开始的派对和活动通知',
    'Two-factor authentication': '双重身份验证',
    'Add an extra layer of security': '增加一层安全保护',
    'This feature will be enabled in the next security update.': '此功能将在下次安全更新中启用。',
    'Active sessions': '活跃会话',
    'Review devices logged into your account': '查看已登录你账户的设备',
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
    'Music playback unavailable': '无法播放音乐',
    'Party music is currently available on Android only.': '目前仅支持在 Android 的 Party 房间播放音乐。',
    'Share audio with the Party?': '与 Party 房间分享音频？',
    'Vamper will share your screen and device audio so everyone can hear this file. Anything visible in the shared screen may be seen by Party participants. Only play audio you have permission to share.':
        'Vamper 将共享你的屏幕和设备音频，让所有人听到此文件。Party 参与者可能会看到共享屏幕上的内容。请仅播放你有权分享的音频。',
    'Continue': '继续',
    'The selected audio file could not be opened.': '无法打开所选音频文件。',
    'The audio filename must be 1–160 characters.': '音频文件名长度必须为 1 到 160 个字符。',
    'Choose an audio file smaller than 100 MB.': '请选择小于 100 MB 的音频文件。',
    'Unable to play music': '无法播放音乐',
    'Music playback failed': '音乐播放失败',
    'Unable to control music': '无法控制音乐',
    'Start screen sharing before resuming the music.': '恢复播放前，请先开始屏幕共享。',
    'Music stopped locally': '已在本机停止音乐',
    'The Party could not be notified that playback stopped.': '无法通知 Party 房间音乐已停止。',
    'Music paused locally': '已在本机暂停音乐',
    'The Party could not be notified that playback paused.': '无法通知 Party 房间音乐已暂停。',
    'Now playing': '正在播放',
    'Music paused': '音乐已暂停',
    'Choosing…': '正在选择…',
    'Play Music': '播放音乐',
    'Pause': '暂停',
    'Resume': '继续播放',
    'Stop Music': '停止音乐',
    'Music sharing is currently Android only.': '目前仅支持在 Android 上分享音乐。',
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
    'Remove temporary app data': 'Supprimer les données temporaires',
    'Name, bio, interests, photo': 'Nom, bio, centres d’intérêt, photo',
    'Change password': 'Modifier le mot de passe',
    'Update your login password': 'Mettre à jour votre mot de passe',
    'Blocked users': 'Utilisateurs bloqués',
    'Manage your block list': 'Gérer votre liste de blocage',
    'Private profile': 'Profil privé',
    'Only approved people can view your profile':
        'Seules les personnes autorisées peuvent voir votre profil',
    'Show online status': 'Afficher le statut en ligne',
    'Let others see when you are active': 'Indiquer aux autres lorsque vous êtes actif',
    'Show in search results': 'Apparaître dans les résultats de recherche',
    'Allow others to discover your profile': 'Permettre aux autres de trouver votre profil',
    'Allow direct messages': 'Autoriser les messages directs',
    'Let users message you without match': 'Autoriser les messages sans rencontre préalable',
    'Push notifications': 'Notifications push',
    'Alerts for likes, messages and party updates':
        'Alertes pour les mentions J’aime, messages et soirées',
    'Match alerts': 'Alertes de rencontre',
    'New likes, matches and reactions': 'Nouveaux J’aime, rencontres et réactions',
    'Party reminders': 'Rappels de soirée',
    'Upcoming party and event notifications': 'Notifications des soirées et événements à venir',
    'Two-factor authentication': 'Authentification à deux facteurs',
    'Add an extra layer of security': 'Ajouter une couche de sécurité',
    'This feature will be enabled in the next security update.':
        'Cette fonctionnalité sera activée lors d’une prochaine mise à jour de sécurité.',
    'Active sessions': 'Sessions actives',
    'Review devices logged into your account': 'Voir les appareils connectés à votre compte',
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
    'Music playback unavailable': 'Lecture de musique indisponible',
    'Party music is currently available on Android only.':
        'La lecture de musique dans une Party est actuellement disponible uniquement sur Android.',
    'Share audio with the Party?': 'Partager l’audio avec la Party ?',
    'Vamper will share your screen and device audio so everyone can hear this file. Anything visible in the shared screen may be seen by Party participants. Only play audio you have permission to share.':
        'Vamper partagera votre écran et l’audio de votre appareil afin que tout le monde entende ce fichier. Les participants de la Party peuvent voir le contenu de l’écran partagé. Ne diffusez que des fichiers audio que vous êtes autorisé à partager.',
    'Continue': 'Continuer',
    'The selected audio file could not be opened.':
        'Impossible d’ouvrir le fichier audio sélectionné.',
    'The audio filename must be 1–160 characters.':
        'Le nom du fichier audio doit comporter entre 1 et 160 caractères.',
    'Choose an audio file smaller than 100 MB.':
        'Choisissez un fichier audio de moins de 100 Mo.',
    'Unable to play music': 'Impossible de lire la musique',
    'Music playback failed': 'Échec de la lecture audio',
    'Unable to control music': 'Impossible de contrôler la musique',
    'Start screen sharing before resuming the music.':
        'Commencez le partage d’écran avant de reprendre la musique.',
    'Music stopped locally': 'Lecture arrêtée sur cet appareil',
    'The Party could not be notified that playback stopped.':
        'Impossible d’informer la Party de l’arrêt de la lecture.',
    'Music paused locally': 'Lecture mise en pause sur cet appareil',
    'The Party could not be notified that playback paused.':
        'Impossible d’informer la Party de la mise en pause.',
    'Now playing': 'En cours de lecture',
    'Music paused': 'Musique en pause',
    'Choosing…': 'Sélection…',
    'Play Music': 'Lire la musique',
    'Pause': 'Pause',
    'Resume': 'Reprendre',
    'Stop Music': 'Arrêter la musique',
    'Music sharing is currently Android only.':
        'Le partage de musique est actuellement disponible uniquement sur Android.',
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

  @override
  Map<String, Map<String, String>> get keys => {
    'en_US': _english,
    'vi_VN': _vietnamese,
    'zh_CN': _chinese,
    'fr_FR': _french,
  };
}
