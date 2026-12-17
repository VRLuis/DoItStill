class MiniPlayerPreferences {
  const MiniPlayerPreferences({
    this.left,
    this.top,
    this.width = 380,
    this.height = 220,
    this.opacity = 0.9,
  });

  static const defaults = MiniPlayerPreferences();

  final double? left;
  final double? top;
  final double width;
  final double height;
  final double opacity;

  MiniPlayerPreferences copyWith({
    double? left,
    double? top,
    double? width,
    double? height,
    double? opacity,
  }) => MiniPlayerPreferences(
    left: left ?? this.left,
    top: top ?? this.top,
    width: width ?? this.width,
    height: height ?? this.height,
    opacity: opacity ?? this.opacity,
  );

  Map<String, Object?> toJson() => {
    'left': left,
    'top': top,
    'width': width,
    'height': height,
    'opacity': opacity,
  };

  factory MiniPlayerPreferences.fromJson(Map<Object?, Object?> json) =>
      MiniPlayerPreferences(
        left: (json['left'] as num?)?.toDouble(),
        top: (json['top'] as num?)?.toDouble(),
        width: (json['width'] as num?)?.toDouble() ?? defaults.width,
        height: (json['height'] as num?)?.toDouble() ?? defaults.height,
        opacity: (json['opacity'] as num?)?.toDouble() ?? defaults.opacity,
      );
}
