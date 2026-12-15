import 'package:flutter_test/flutter_test.dart';
import 'package:vamper/models/profile_appearance.dart';

void main() {
  test('profile themes and effects have unique stable IDs', () {
    final themeIds = profileThemeChoices.map((theme) => theme.id).toSet();
    final effectIds = profileEffectChoices.map((effect) => effect.id).toSet();

    expect(themeIds.length, profileThemeChoices.length);
    expect(effectIds.length, profileEffectChoices.length);
    expect(themeIds, containsAll(['rainbow', 'christmas', 'lunar_new_year']));
    expect(effectIds, containsAll(['snowfall', 'hearts', 'confetti']));
  });

  test('unknown appearance IDs use the default profile style', () {
    expect(profileThemeForId('unknown').id, 'classic');
    expect(profileEffectForId('unknown').id, 'none');
  });
}
