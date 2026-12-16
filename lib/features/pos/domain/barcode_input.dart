// lib/features/pos/domain/barcode_input.dart

/// مصير خانة البحث بعد ما صنف يتضاف للسلة.
///
/// الشاشة بتفرّق بين تلات استخدامات مختلفة، وكل واحد ليه تركيز مختلف:
/// - **اختيار من نتايج البحث**: المندوب بيكمّل بحثه، فالنص بيفضل زي ما هو
///   ومحدّد كله، وأول حرف جديد بيمسحه.
/// - **مسح باركود**: المندوب بيمسح ورا بعضه، وقارئ الباركود بيبعت الأرقام
///   للمكان اللي عليه التركيز — فالكيبورد لازم يفضل على خانة البحث، وإلا
///   المسح الجاي هيتبعت لحقل الكمية.
/// - **بحث بالاسم**: اللي بيدوّر بالاسم بيكتب الكمية بعد ما يختار، فالتركيز
///   بيروح لحقل الكمية.
enum SearchAfterAdd {
  keepText,
  clearKeepSearchFocus,
  clearFocusQuantity,
}

/// أقل عدد أرقام نعتبره باركود.
///
/// الباركودات في الكتالوج 13 رقم، والقارئ بيبعت أرقام بس. 8 سايب هامش
/// للأكواد الأقصر، ومن غير ما ناكل بحث بالاسم (كلمة فيها أرقام).
const int kMinBarcodeDigits = 8;

/// المدخل ده باركود ولا بحث؟
///
/// أرقام بس (بعد trim) وطولها [kMinBarcodeDigits] على الأقل. الأرقام
/// العربية-الهندية (٠-٩) والفارسية (۰-۹) بتتحسب أرقام، زي ما البحث نفسه
/// بيتعامل معاها.
bool looksLikeBarcode(String value) {
  final String text = value.trim();
  if (text.length < kMinBarcodeDigits) return false;
  for (final int rune in text.runes) {
    if (!_isDigit(rune)) return false;
  }
  return true;
}

bool _isDigit(int rune) =>
    (rune >= 0x30 && rune <= 0x39) || // 0-9
    (rune >= 0x0660 && rune <= 0x0669) || // ٠-٩
    (rune >= 0x06F0 && rune <= 0x06F9); // ۰-۹

/// مصير خانة البحث بعد إضافة صنف من مسار البحث/الباركود (مش من دوسة على
/// نتيجة).
SearchAfterAdd searchAfterAddFor(String enteredText) => looksLikeBarcode(
      enteredText,
    )
        ? SearchAfterAdd.clearKeepSearchFocus
        : SearchAfterAdd.clearFocusQuantity;

/// بعد مسحة/بحث مالقاش حاجة: نفضّي الخانة ولا نسيب النص؟
///
/// الباركود اللي مش موجود لازم يتفضّى، وإلا المسحة اللي بعدها بتتضاف على نصه
/// («سكر6221000100001») وكل مسحة بعدها تضيع من غير ما حد ياخد باله.
/// البحث بالاسم بيسيب النص، عشان اللي كتب كلمة غلط يشوفها ويصحّحها.
bool shouldClearAfterFailedSubmit(String value) {
  final String text = value.trim();
  if (text.isEmpty) return false;
  return hasBarcodeDigitsAtEnd(text);
}

/// مسحة اتضافت على نص قديم: «79» في خانة المبلغ + «6221031040115» من القارئ
/// = «796221031040115». مش باركود لوحده، بس آخره أرقام مسحة.
bool hasBarcodeDigitsAtEnd(String value) {
  final String text = value.trim();
  if (text.isEmpty) return false;
  if (looksLikeBarcode(text)) return true;
  int trailingDigits = 0;
  for (final int rune in text.runes.toList().reversed) {
    if (!_isDigit(rune)) break;
    trailingDigits++;
  }
  return trailingDigits >= kMinBarcodeDigits;
}
