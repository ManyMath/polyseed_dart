extension EqualList on List {
  bool equals(List list) {
    if (length != list.length) return false;
    for (var i = 0; i < length; i++) {
      if (this[i] != list[i]) return false;
    }
    return true;
  }

  bool notEquals(List list) => !equals(list);

  bool containsAll(List list) {
    for (var value in list) {
      if (!contains(value)) return false;
    }
    return true;
  }
}
