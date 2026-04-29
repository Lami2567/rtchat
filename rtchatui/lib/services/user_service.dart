import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class UserService {
  static late SharedPreferences _prefs;
  static const String userIdKey = 'user_id';
  static const String contactsKey = 'contacts';

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    if (_prefs.getString(userIdKey) == null) {
      const uuid = Uuid();
      String newId = uuid.v4().substring(0, 8);
      await _prefs.setString(userIdKey, newId);
    }
  }

  static String get userId => _prefs.getString(userIdKey)!;

  static Future<void> addContact(String contactId) async {
    List<String> contacts = getContacts();
    if (!contacts.contains(contactId) && contactId != userId) {
      contacts.add(contactId);
      await _prefs.setStringList(contactsKey, contacts);
    }
  }

  static List<String> getContacts() {
    return _prefs.getStringList(contactsKey) ?? [];
  }

  static Future<void> clearContacts() async {
    await _prefs.remove(contactsKey);
  }

  static String generateMessageId() => const Uuid().v4();
}