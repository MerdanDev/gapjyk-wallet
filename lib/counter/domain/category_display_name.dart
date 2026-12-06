import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/l10n/l10n.dart';

/// User-facing category names. Unedited default categories carry a
/// `nameKey` and are shown in the app's language; everything else shows the
/// stored name.
extension CategoryDisplayName on CounterCategory {
  String displayName(AppLocalizations l10n) => switch (nameKey) {
        'foodDrinks' => l10n.categoryFoodDrinks,
        'groceries' => l10n.categoryGroceries,
        'transport' => l10n.categoryTransport,
        'shopping' => l10n.categoryShopping,
        'bills' => l10n.categoryBills,
        'rent' => l10n.categoryRent,
        'health' => l10n.categoryHealth,
        'entertainment' => l10n.categoryEntertainment,
        'education' => l10n.categoryEducation,
        'travel' => l10n.categoryTravel,
        'salary' => l10n.categorySalary,
        'business' => l10n.categoryBusiness,
        'investments' => l10n.categoryInvestments,
        'gifts' => l10n.categoryGifts,
        'other' => l10n.categoryOther,
        _ => name,
      };
}
