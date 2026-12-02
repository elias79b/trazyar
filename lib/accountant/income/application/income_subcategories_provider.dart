import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class IncomeSubcategory {
  const IncomeSubcategory(this.id, this.parentId, this.name, this.isActive);

  final String id;
  final String parentId;
  final String name;
  final bool isActive;
}

final incomeSubcategoriesProvider = FutureProvider.autoDispose
    .family<List<IncomeSubcategory>, String>((ref, companyId) async {
      final rows = await Supabase.instance.client
          .from('income_subcategories')
          .select('id, parent_category_id, name, is_active')
          .eq('company_id', companyId)
          .order('name');

      return [
        for (final row in rows)
          IncomeSubcategory(
            row['id'] as String,
            row['parent_category_id'] as String,
            row['name'] as String,
            row['is_active'] as bool,
          ),
      ];
    });
