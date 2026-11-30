/// The backend's password rule: at least 8 characters, with a letter and a digit.
bool isStrongPassword(String? value) =>
    value != null && value.length >= 8 && value.contains(RegExp(r'[A-Za-z]')) && value.contains(RegExp(r'[0-9]'));
