/// Deep value equality for JSON-compatible structures (`Map`, `List`, scalars).
bool deepEquals(Object? a, Object? b) => switch ((a, b)) {
  _ when identical(a, b) => true,
  (final Map<Object?, Object?> aMap, final Map<Object?, Object?> bMap) =>
    aMap.length == bMap.length &&
        aMap.entries.every(
          (entry) =>
              bMap.containsKey(entry.key) &&
              deepEquals(entry.value, bMap[entry.key]),
        ),
  (final List<Object?> aList, final List<Object?> bList) =>
    aList.length == bList.length &&
        aList.indexed.every((entry) => deepEquals(entry.$2, bList[entry.$1])),
  _ => a == b,
};
