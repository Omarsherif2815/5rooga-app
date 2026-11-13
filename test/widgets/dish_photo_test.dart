import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/theme/app_theme.dart';
import 'package:rooga/widgets/dish_photo.dart';

const dish = MenuItem(
  id: 'koshary',
  name: 'Koshary',
  price: Money.egp(90),
  section: MenuSection.mains,
);

const cloudinaryUrl =
    'https://res.cloudinary.com/demo/image/upload/v1/rooga/dishes/k.jpg';

Future<void> pumpPhoto(
  WidgetTester tester,
  MenuItem item, {
  double? width = 56,
  double? height = 56,
  ThemeMode mode = ThemeMode.light,
}) async {
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: mode,
      home: Scaffold(
        body: Center(
          child: DishPhoto(item: item, width: width, height: height),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('no photo shows the section placeholder', (tester) async {
    await pumpPhoto(tester, dish);
    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(Icons.dinner_dining_outlined), findsOneWidget);
  });

  testWidgets('an https photo loads from the network, as a square thumb', (
    tester,
  ) async {
    await pumpPhoto(tester, dish.copyWith(photoPath: cloudinaryUrl));
    final image = tester.widget<Image>(find.byType(Image)).image;
    expect(image, isA<NetworkImage>());
    expect(
      (image as NetworkImage).url,
      'https://res.cloudinary.com/demo/image/upload/'
      'c_fill,w_112,h_112,q_auto,f_auto/v1/rooga/dishes/k.jpg',
    );
    // The placeholder shows until (or unless) the photo arrives.
    expect(find.byIcon(Icons.dinner_dining_outlined), findsOneWidget);
  });

  testWidgets('a wide box loads the photo itself', (tester) async {
    await pumpPhoto(
      tester,
      dish.copyWith(photoPath: cloudinaryUrl),
      width: 160,
      height: 104,
    );
    final image = tester.widget<Image>(find.byType(Image)).image;
    expect((image as NetworkImage).url, cloudinaryUrl);
  });

  testWidgets('a local path loads from a file', (tester) async {
    await pumpPhoto(tester, dish.copyWith(photoPath: '/no/such/photo.jpg'));
    final image = tester.widget<Image>(find.byType(Image)).image;
    expect(image, isA<FileImage>());
  });

  for (final path in [cloudinaryUrl, '/no/such/photo.jpg']) {
    testWidgets('a photo that fails to load shows the placeholder ($path)', (
      tester,
    ) async {
      await pumpPhoto(tester, dish.copyWith(photoPath: path));
      final image = tester.widget<Image>(find.byType(Image));
      final context = tester.element(find.byType(Image));
      // What the Image shows when loading fails, in dark mode too.
      final fallback = image.errorBuilder!(context, Exception('404'), null);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: ThemeMode.dark,
          home: Scaffold(body: Center(child: fallback)),
        ),
      );
      expect(find.byIcon(Icons.dinner_dining_outlined), findsOneWidget);
    });
  }
}
