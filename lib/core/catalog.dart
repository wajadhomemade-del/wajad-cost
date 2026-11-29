import 'units.dart';

/// Suggestions for the ingredient form. They only pre-fill name, category,
/// unit and density; they never carry prices. The list is not a limit: any
/// custom ingredient can be created.
class CommonIngredient {
  const CommonIngredient(this.key, this.category, this.unit, [this.density]);

  final String key;
  final String category;
  final AppUnit unit;

  /// Grams per millilitre (editable by the user).
  final double? density;

  String get nameKey => 'ing_$key';
}

const List<CommonIngredient> commonIngredients = [
  CommonIngredient('strong_white_flour', 'flour', AppUnit.kg),
  CommonIngredient('whole_wheat_flour', 'flour', AppUnit.kg),
  CommonIngredient('bread_flour', 'flour', AppUnit.kg),
  CommonIngredient('sugar', 'sweetener', AppUnit.kg),
  CommonIngredient('honey', 'sweetener', AppUnit.kg, 1.42),
  CommonIngredient('salt', 'seasoning', AppUnit.kg),
  CommonIngredient('instant_yeast', 'leavening', AppUnit.g),
  CommonIngredient('fresh_yeast', 'leavening', AppUnit.g),
  CommonIngredient('milk', 'dairy', AppUnit.l, 1.03),
  CommonIngredient('powdered_milk', 'dairy', AppUnit.kg),
  CommonIngredient('butter', 'fat', AppUnit.kg),
  CommonIngredient('margarine', 'fat', AppUnit.kg),
  CommonIngredient('olive_oil', 'fat', AppUnit.l, 0.91),
  CommonIngredient('vegetable_oil', 'fat', AppUnit.l, 0.92),
  CommonIngredient('eggs', 'eggs', AppUnit.piece),
  CommonIngredient('water', 'other', AppUnit.l, 1.0),
  CommonIngredient('bread_improver', 'additive', AppUnit.g),
  CommonIngredient('sourdough_starter', 'leavening', AppUnit.g),
  CommonIngredient('seeds', 'seeds', AppUnit.kg),
  CommonIngredient('cheese', 'filling', AppUnit.kg),
  CommonIngredient('chocolate', 'filling', AppUnit.kg),
  CommonIngredient('packaging_materials', 'packaging', AppUnit.piece),
  CommonIngredient('stickers', 'packaging', AppUnit.piece),
  CommonIngredient('plastic_bags', 'packaging', AppUnit.piece),
];

const List<String> ingredientCategories = [
  'flour',
  'sweetener',
  'seasoning',
  'leavening',
  'dairy',
  'fat',
  'eggs',
  'additive',
  'seeds',
  'filling',
  'packaging',
  'other',
];
