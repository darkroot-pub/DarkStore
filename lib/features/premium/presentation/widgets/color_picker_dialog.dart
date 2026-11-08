import 'package:flutter/material.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/app_dialog.dart';

/// Lets a Premium member build any accent colour (hue / saturation /
/// brightness sliders, or a #RRGGBB code) with a live preview.
Future<Color?> showCustomColorDialog(BuildContext context, Color initial) {
  return showAppDialog<Color>(
    context,
    builder: (_) => _ColorPickerDialog(initial: initial),
  );
}

class _ColorPickerDialog extends StatefulWidget {
  final Color initial;
  const _ColorPickerDialog({required this.initial});
  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  late HSVColor _hsv;
  late final TextEditingController _hex;
  String? _hexError;

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initial);
    _hex = TextEditingController(text: _toHex(_hsv.toColor()));
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  static String _toHex(Color c) =>
      '#${(c.value & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  void _set(HSVColor v) {
    setState(() {
      _hsv = v;
      _hexError = null;
      _hex.text = _toHex(v.toColor());
    });
  }

  void _fromHex(String t) {
    var s = t.trim().replaceAll('#', '');
    if (s.length == 3) s = s.split('').map((c) => '$c$c').join();
    final v = s.length == 6 ? int.tryParse(s, radix: 16) : null;
    if (v == null) {
      setState(() => _hexError = 'Use a code like #2563EB');
      return;
    }
    setState(() {
      _hexError = null;
      _hsv = HSVColor.fromColor(Color(0xFF000000 | v));
    });
  }

  Widget _slider(String label, double value, double max, ValueChanged<double> on,
      {List<Color>? track}) {
    return Row(
      children: [
        SizedBox(
          width: 28,
          child: Text(label,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: Pal.sub)),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 10,
              activeTrackColor: track == null ? null : Colors.transparent,
              inactiveTrackColor: track == null ? null : Colors.transparent,
              thumbColor: Colors.white,
              overlayColor: _hsv.toColor().withOpacity(0.15),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (track != null)
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 17),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          gradient: LinearGradient(colors: track),
                        ),
                      ),
                    ),
                  ),
                Slider(value: value, min: 0, max: max, onChanged: on),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = _hsv.toColor();
    final hues = [
      for (var h = 0; h <= 360; h += 60) HSVColor.fromAHSV(1, (h % 360).toDouble(), 1, 1).toColor()
    ];
    return AppDialog(
      icon: Icons.palette_rounded,
      iconColor: color,
      title: 'Custom accent colour',
      message: 'Mix your own colour. It is applied across the whole store.',
      primaryText: 'Apply colour',
      secondaryText: 'Cancel',
      onPrimary: _hexError == null ? () => Navigator.of(context).pop(color) : null,
      onSecondary: () => Navigator.of(context).pop(),
      content: Column(
        children: [
          Container(
            height: 54,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(16),
            ),
            alignment: Alignment.center,
            child: Text(
              'Preview',
              style: TextStyle(
                color: color.computeLuminance() > 0.55
                    ? Colors.black87
                    : Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 10),
          _slider('Hue', _hsv.hue, 360,
              (v) => _set(_hsv.withHue(v)), track: hues),
          _slider(
              'Sat',
              _hsv.saturation,
              1,
              (v) => _set(_hsv.withSaturation(v)),
              track: [
                HSVColor.fromAHSV(1, _hsv.hue, 0, _hsv.value).toColor(),
                HSVColor.fromAHSV(1, _hsv.hue, 1, _hsv.value).toColor(),
              ]),
          _slider(
              'Bri',
              _hsv.value,
              1,
              (v) => _set(_hsv.withValue(v)),
              track: [
                Colors.black,
                HSVColor.fromAHSV(1, _hsv.hue, _hsv.saturation, 1).toColor(),
              ]),
          const SizedBox(height: 6),
          TextField(
            controller: _hex,
            onChanged: _fromHex,
            textCapitalization: TextCapitalization.characters,
            style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              labelText: 'Hex code',
              errorText: _hexError,
              isDense: true,
              filled: true,
              fillColor: Pal.field,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
