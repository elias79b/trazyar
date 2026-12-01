import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SettingsRepository {
  final SupabaseClient _client = Supabase.instance.client;

  //==========================
  // Owner Profile
  //==========================

  Future<Map<String, dynamic>> getOwnerProfile() async {
    final user = _client.auth.currentUser!;

    final data =
        await _client.from('users').select().eq('id', user.id).single();

    return Map<String, dynamic>.from(data);
  }

  Future<void> updateOwnerProfile({
    required String fullName,
    required String email,
    required String phone,
  }) async {
    final user = _client.auth.currentUser!;

    await _client
        .from('users')
        .update({
          'full_name': fullName,
          'email': email,
          'phone': phone,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', user.id);
  }

  //==========================
  // Company
  //==========================

  Future<List<Map<String, dynamic>>> getCompaniesForSettings() async {
    return _client.from('companies')
        .select('id, name, phone, email, website, address, logo_url')
        .order('name');
  }

  Future<void> updateCompany({
    required String companyId,
    required String name,
    required String phone,
    required String email,
    required String website,
    required String address,
  }) async {
    await _client.from('companies').update({
      'name': name, 'phone': phone, 'email': email,
      'website': website, 'address': address,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', companyId).select('id').single();
  }

  Future<String> uploadCompanyLogo(String companyId, XFile image) async {
    const limit = 512 * 1024;
    if (await image.length() > limit) {
      throw const FormatException('حجم لوگو باید حداکثر ۵۱۲ کیلوبایت باشد.');
    }
    final bytes = await image.readAsBytes();
    if (bytes.length > limit || bytes.length < 12) {
      throw const FormatException('فایل لوگو معتبر نیست.');
    }
    final header = String.fromCharCodes(bytes.take(12));
    final contentType = switch (header) {
      String() when bytes[0] == 137 && header.substring(1, 4) == 'PNG' => 'image/png',
      String() when bytes[0] == 255 && bytes[1] == 216 => 'image/jpeg',
      String() when header.startsWith('RIFF') && header.endsWith('WEBP') => 'image/webp',
      _ => throw const FormatException('فرمت PNG، JPEG یا WEBP را انتخاب کنید.'),
    };
    final userId = _client.auth.currentUser!.id;
    // فایل جدید روی همان مسیر جایگزین می‌شود تا فضای اضافه مصرف نشود.
    final path = '$userId/$companyId/logo';
    final logos = _client.storage.from('company-logos');
    await logos.uploadBinary(path, bytes, fileOptions: FileOptions(
      upsert: true, contentType: contentType, cacheControl: '60',
    ));
    final url = '${logos.getPublicUrl(path)}?v=${DateTime.now().millisecondsSinceEpoch}';
    await _client.from('companies').update({'logo_url': url})
        .eq('id', companyId).select('id').single();
    return url;
  }

  //==========================
  // Settings
  //==========================

  Future<Map<String, dynamic>> getSettings() async {
    final user = _client.auth.currentUser!;

    final data =
        await _client
            .from('settings')
            .select()
            .eq('owner_id', user.id)
            .maybeSingle();

    if (data != null) {
      return Map<String, dynamic>.from(data);
    }

    await _client.from('settings').insert({'owner_id': user.id});

    final created =
        await _client
            .from('settings')
            .select()
            .eq('owner_id', user.id)
            .single();

    return Map<String, dynamic>.from(created);
  }

  Future<void> updateGeneralSettings({
    required String language,
    required String currency,
    required String timezone,
    required String calendar,
  }) async {
    final user = _client.auth.currentUser!;

    await _client
        .from('settings')
        .update({
          'language': language,
          'currency': currency,
          'timezone': timezone,
          'calendar': calendar,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('owner_id', user.id);
  }

  Future<void> updateNotificationSettings({
    required bool email,
    required bool sms,
    required bool push,
    required bool login,
    required bool backup,
    required bool update,
  }) async {
    final user = _client.auth.currentUser!;

    await _client
        .from('settings')
        .update({
          'email_notifications': email,
          'sms_notifications': sms,
          'push_notifications': push,
          'login_notifications': login,
          'backup_notifications': backup,
          'update_notifications': update,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('owner_id', user.id);
  }

  Future<void> updateBackupSettings({
    required bool autoBackup,
    required bool cloudBackup,
    required String period,
    required String time,
  }) async {
    final user = _client.auth.currentUser!;

    await _client
        .from('settings')
        .update({
          'auto_backup': autoBackup,
          'cloud_backup': cloudBackup,
          'backup_period': period,
          'backup_time': time,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('owner_id', user.id);
  }

  //==========================
  // Subscription
  //==========================

  Future<Map<String, dynamic>> getSubscription() async {
    final subscription =
        await _client
            .from('subscriptions')
            .select('*,plans(*)')
            .limit(1)
            .maybeSingle();

    if (subscription == null) {
      return {};
    }

    return Map<String, dynamic>.from(subscription);
  }
  //==========================
  // Password
  //==========================

  Future<void> changePassword(String password) async {
    await _client.auth.updateUser(UserAttributes(password: password));
  }

  //==========================
  // System Info
  //==========================

  Future<Map<String, dynamic>> getSystemInfo() async {
    return {
      "app_name": "ترازیار",
      "version": "1.0.0",
      "database": "Supabase",
      "flutter": "3.29.3",
      "dart": "3.7.2",
    };
  }

  //==========================
  // Refresh Helpers
  //==========================

  Future<void> refreshSettings() async {
    await getSettings();
  }

  Future<void> refreshProfile() async {
    await getOwnerProfile();
  }

  Future<void> refreshSubscription() async {
    await getSubscription();
  }

  //==========================
  // Sign Out
  //==========================

  Future<void> signOut() async {
    await _client.auth.signOut();
  }
}
