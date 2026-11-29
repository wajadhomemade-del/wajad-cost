enum UnitDim { weight, volume, count }

/// Units supported for purchases and recipes.
/// [factor] converts one of the unit into the base unit of its dimension
/// (gram for weight, millilitre for volume, piece for count).
enum AppUnit {
  g(UnitDim.weight, 1),
  kg(UnitDim.weight, 1000),
  ml(UnitDim.volume, 1),
  l(UnitDim.volume, 1000),
  piece(UnitDim.count, 1);

  const AppUnit(this.dim, this.factor);

  final UnitDim dim;
  final double factor;

  String get labelKey => 'unit_$name';

  static AppUnit parse(String? s) =>
      AppUnit.values.firstWhere((u) => u.name == s, orElse: () => AppUnit.g);

  static List<AppUnit> ofDim(UnitDim d) =>
      AppUnit.values.where((u) => u.dim == d).toList();

  /// The base unit (g, ml or piece) of a dimension.
  static AppUnit baseOf(UnitDim d) {
    switch (d) {
      case UnitDim.weight:
        return AppUnit.g;
      case UnitDim.volume:
        return AppUnit.ml;
      case UnitDim.count:
        return AppUnit.piece;
    }
  }

  /// The larger unit used to display a cost per kg / litre / piece.
  AppUnit get displayUnit {
    switch (dim) {
      case UnitDim.weight:
        return AppUnit.kg;
      case UnitDim.volume:
        return AppUnit.l;
      case UnitDim.count:
        return AppUnit.piece;
    }
  }
}
