import 'package:flutter/painting.dart';

import '../../../theme/palette.dart';

/// The developer panel's text sizes: the app's type scale, each step one notch smaller (a calmer, denser screen).
class PTy {
  PTy._();
  static TextStyle get headline => Ty.headline.copyWith(fontSize: 19);
  static TextStyle get title => Ty.title.copyWith(fontSize: 16);
  static TextStyle get subtitle => Ty.subtitle.copyWith(fontSize: 14);
  static TextStyle get body => Ty.body.copyWith(fontSize: 13);
  static TextStyle get small => Ty.small.copyWith(fontSize: 12);
  static TextStyle get label => Ty.label.copyWith(fontSize: 12.5);
  static TextStyle get caption => Ty.caption.copyWith(fontSize: 11);
}
