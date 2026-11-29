import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/server_availability_controller.dart';

class ServerAvailabilityGate extends StatelessWidget {
  const ServerAvailabilityGate({required this.child, super.key});

  final Widget child;

  static const _rose = Color(0xFFE94368);
  static const _pink = Color(0xFFFF789B);
  static const _ink = Color(0xFF28202D);

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<ServerAvailabilityController>();
    return Obx(() {
      final status = controller.state.value;
      if (status != ServerAvailability.maintenance) return child;

      final message = controller.maintenanceMessage.value;

      // Replacing the unavailable subtree disposes active screens and their
      // timers. When service returns, the app is recreated from its splash page.
      return Scaffold(
        backgroundColor: const Color(0xFFFFF7F9),
        body: Stack(
          children: [
            const Positioned(
              top: -115,
              right: -90,
              child: _BackgroundOrb(size: 310, opacity: 0.11),
            ),
            const Positioned(
              bottom: -145,
              left: -105,
              child: _BackgroundOrb(size: 330, opacity: 0.08),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 30,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 470),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(30, 28, 30, 24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(color: const Color(0xFFF5DCE3)),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x18C62F58),
                            blurRadius: 42,
                            offset: Offset(0, 18),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [_rose, _pink],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: const Icon(
                                  Icons.favorite_rounded,
                                  color: Colors.white,
                                  size: 19,
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Text(
                                'VAMPER',
                                style: TextStyle(
                                  color: _ink,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 2.1,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 30),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF0F4),
                              borderRadius: BorderRadius.circular(30),
                              border: Border.all(
                                color: const Color(0xFFFFD5E0),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.handyman_rounded,
                                  color: _rose,
                                  size: 15,
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  'SCHEDULED MAINTENANCE',
                                  style: const TextStyle(
                                    color: _rose,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.05,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          Container(
                            width: 100,
                            height: 100,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(
                                colors: [_rose, _pink],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x36E94368),
                                  blurRadius: 25,
                                  offset: Offset(0, 10),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.build_rounded,
                              color: Colors.white,
                              size: 42,
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'We’ll be back soon',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 25,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.45,
                            ),
                          ),
                          const SizedBox(height: 11),
                          Text(
                            message,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFF74717D),
                              height: 1.65,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 25),
                          Obx(() {
                            final retrying = controller.isRetrying.value;
                            return SizedBox(
                              width: double.infinity,
                              height: 50,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [_rose, _pink],
                                    begin: Alignment.centerLeft,
                                    end: Alignment.centerRight,
                                  ),
                                  borderRadius: BorderRadius.circular(15),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x2EE94368),
                                      blurRadius: 15,
                                      offset: Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: FilledButton.icon(
                                  onPressed: retrying
                                      ? null
                                      : () => controller.checkNow(
                                          userRequested: true,
                                        ),
                                  icon: retrying
                                      ? const SizedBox(
                                          width: 17,
                                          height: 17,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.refresh_rounded,
                                          size: 19,
                                        ),
                                  label: Text(
                                    retrying ? 'Checking…' : 'Try again',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.transparent,
                                    disabledBackgroundColor: Colors.transparent,
                                    foregroundColor: Colors.white,
                                    disabledForegroundColor: Colors.white,
                                    shadowColor: Colors.transparent,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(15),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                          const SizedBox(height: 20),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.only(top: 17),
                            decoration: const BoxDecoration(
                              border: Border(
                                top: BorderSide(color: Color(0xFFF3E9EC)),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.autorenew_rounded,
                                  color: _rose,
                                  size: 16,
                                ),
                                const SizedBox(width: 7),
                                Flexible(
                                  child: Text(
                                    'We’ll keep checking and reconnect automatically.',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Color(0xFF8B8490),
                                      fontSize: 11,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    });
  }
}

class _BackgroundOrb extends StatelessWidget {
  const _BackgroundOrb({required this.size, required this.opacity});

  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              const Color(0xFFFF6F91).withValues(alpha: opacity),
              const Color(0xFFFF6F91).withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }
}
