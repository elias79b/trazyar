import 'package:flutter/material.dart';
import 'package:tarazyar/core/constants/brand.dart';

class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.width = 124});
  final double width;

  @override
  Widget build(BuildContext context) {
    // فایل اصلی لوگو حاشیهٔ سفید دارد. فقط ناحیهٔ مرکزی آن در رابط دیده می‌شود.
    return SizedBox(
      width: width,
      height: width * .44,
      child: ClipRect(
        child: OverflowBox(
          minHeight: 0,
          maxHeight: width * 1.25,
          child: Image.asset(
            Brand.logo,
            width: width,
            fit: BoxFit.fitWidth,
            semanticLabel: 'لوگوی ترازیار',
          ),
        ),
      ),
    );
  }
}
