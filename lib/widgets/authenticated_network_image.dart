import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/constants/api_constants.dart';

class AuthenticatedNetworkImage extends StatefulWidget {
  final String url;
  final BoxFit fit;
  final Alignment alignment;
  final ImageErrorWidgetBuilder? errorBuilder;
  final ImageLoadingBuilder? loadingBuilder;

  const AuthenticatedNetworkImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.errorBuilder,
    this.loadingBuilder,
  });

  @override
  State<AuthenticatedNetworkImage> createState() =>
      _AuthenticatedNetworkImageState();
}

class _AuthenticatedNetworkImageState extends State<AuthenticatedNetworkImage> {
  late Future<Map<String, String>> _headers;

  @override
  void initState() {
    super.initState();
    _headers = _loadHeaders();
  }

  @override
  void didUpdateWidget(covariant AuthenticatedNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _headers = _loadHeaders();
    }
  }

  Future<Map<String, String>> _loadHeaders() async {
    final imageUri = Uri.tryParse(widget.url);
    final apiUri = Uri.tryParse(ApiConstants.baseUrl);
    if (imageUri == null ||
        apiUri == null ||
        imageUri.scheme != apiUri.scheme ||
        imageUri.host != apiUri.host ||
        imageUri.port != apiUri.port ||
        !imageUri.path.endsWith('/post-image.php')) {
      return {};
    }

    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString(ApiConstants.keyToken);
    if (token == null || token.isEmpty) return {};
    return {'Authorization': 'Bearer $token'};
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, String>>(
      future: _headers,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return widget.errorBuilder?.call(
                context,
                snapshot.error!,
                StackTrace.current,
              ) ??
              const Icon(Icons.broken_image);
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        return Image.network(
          widget.url,
          headers: snapshot.data,
          fit: widget.fit,
          alignment: widget.alignment,
          errorBuilder: widget.errorBuilder,
          loadingBuilder: widget.loadingBuilder,
        );
      },
    );
  }
}
