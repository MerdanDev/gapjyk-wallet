import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/counter_category.dart';

/// Builds with the category that [uuid] names, rebuilding when that category
/// changes. Entries hold only their category's uuid, so a rename or recolour
/// leaves the transaction state as it was; this is what shows the update.
class CategoryBuilder extends StatelessWidget {
  const CategoryBuilder({
    required this.uuid,
    required this.builder,
    super.key,
  });

  final String? uuid;
  final Widget Function(BuildContext context, CounterCategory? category)
      builder;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<CounterCategoryCubit, List<CounterCategory>,
        CounterCategory?>(
      bloc: CounterCategoryCubit.instance,
      selector: (_) => CounterCategoryCubit.instance.byUuid(uuid),
      builder: builder,
    );
  }
}
