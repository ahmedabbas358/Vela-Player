/// Video Aspect Ratio scaling modes (matching MX Player's cycling modes).
enum VideoAspectMode {
  fit('ملاءمة (Fit)', 'Fit'),
  stretch('تمديد (Stretch)', 'Stretch'),
  fill('قص (Crop)', 'Crop'),
  original('100% (الأصلي)', '100%'),
  ratio16x9('16:9 عريض', '16:9'),
  ratio21x9('21:9 سينمائي', '21:9');

  final String labelAr;
  final String shortLabel;
  const VideoAspectMode(this.labelAr, this.shortLabel);

  /// Cycles to the next aspect mode just like MX Player's corner aspect button.
  VideoAspectMode get next {
    const order = VideoAspectMode.values;
    return order[(index + 1) % order.length];
  }
}
