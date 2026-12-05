// `canonicalJson` must match Toxen3's `canonical` (JSON.stringify with
// sorted keys) byte for byte: info tie-breaks compare these strings. The
// expected strings were produced by Node.
import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/sync/json_equality.dart";

void main() {
  group("canonicalJson", () {
    test("numbers print as JavaScript prints them", () {
      const cases = <(num, String)>[
        (1, "1"),
        (1.0, "1"),
        (1.5, "1.5"),
        (-0.0, "0"),
        (0, "0"),
        (1e21, "1e+21"),
        (1e-7, "1e-7"),
        (0.000001, "0.000001"),
        (123456789.123, "123456789.123"),
        (5e-324, "5e-324"),
        (1.7976931348623157e308, "1.7976931348623157e+308"),
        (0.30000000000000004, "0.30000000000000004"),
        (100, "100"),
        (1e20, "100000000000000000000"),
        (9007199254740994, "9007199254740994"),
        (9007199254740994.0, "9007199254740994"),
        (-1.5e-10, "-1.5e-10"),
        (123e-20, "1.23e-18"),
        (1.25e+25, "1.25e+25"),
        (-42, "-42"),
      ];
      for (final (value, expected) in cases) {
        expect(canonicalJson(value), expected, reason: "$value");
      }
      expect(canonicalJson(0.1 + 0.2), "0.30000000000000004");
      expect(canonicalJson(double.nan), "null");
      expect(canonicalJson(double.infinity), "null");
    });

    test("strings are escaped as JSON.stringify escapes them", () {
      const cases = <String, String>{
        "plain": r'"plain"',
        'quote" backslash\\ slash/': r'"quote\" backslash\\ slash/"',
        "\b\f\n\r\t": r'"\b\f\n\r\t"',
        "\u0000\u0001\u001f\u007f": '"\\u0000\\u0001\\u001f\u007f"',
        "é ü 日本": '"é ü 日本"',
        "  ": '"  "',
        "😀": '"😀"',
        "\ud800": r'"\ud800"',
        "x\udc00y": r'"x\udc00y"',
      };
      for (final MapEntry(key: value, value: expected) in cases.entries) {
        expect(canonicalJson(value), expected, reason: value);
      }
    });

    test("keys: array indices first in numeric order, then UTF-16 order", () {
      final keys = <String, Object?>{
        "b": 1,
        "a": 2,
        "10": 3,
        "9": 4,
        "01": 5,
        "A": 6,
        "é": 7,
        "😀": 8,
        "ﬀ": 9,
        "4294967294": 10,
        "4294967295": 11,
        "-1": 12,
        "": 13,
      };
      expect(
        canonicalJson(keys),
        '{"9":4,"10":3,"4294967294":10,"":13,"-1":12,"01":5,'
        '"4294967295":11,"A":6,"a":2,"b":1,"é":7,"😀":8,"ﬀ":9}',
      );
    });

    test("nested values", () {
      expect(
        canonicalJson({
          "z": [
            null,
            true,
            false,
            {
              "y": 1,
              "x": [
                {"b": 2, "a": 1},
              ],
            },
          ],
          "a": <String, Object?>{},
          "m": <Object?>[],
        }),
        '{"a":{},"m":[],"z":[null,true,false,{"x":[{"a":1,"b":2}],"y":1}]}',
      );
    });

    test("key order of the input doesn't matter", () {
      expect(canonicalJson({"a": 1, "b": 2}), canonicalJson({"b": 2, "a": 1}));
    });
  });

  group("jsonEquals", () {
    test("maps ignore order, lists don't", () {
      expect(jsonEquals({"a": 1, "b": 2}, {"b": 2, "a": 1}), isTrue);
      expect(jsonEquals([1, 2], [2, 1]), isFalse);
      expect(jsonEquals([1, 2], [1, 2]), isTrue);
    });

    test("null is a value, distinct from a missing key", () {
      expect(jsonEquals({"a": null}, <String, Object?>{}), isFalse);
      expect(jsonEquals(<String, Object?>{}, {"a": null}), isFalse);
      expect(jsonEquals({"a": null}, {"a": null}), isTrue);
      expect(jsonEquals(null, null), isTrue);
      expect(jsonEquals(null, 0), isFalse);
    });

    test("numbers compare by value", () {
      expect(jsonEquals(1, 1.0), isTrue);
      expect(jsonEquals({"x": 1}, {"x": 1.0}), isTrue);
      expect(jsonEquals(double.nan, double.nan), isTrue);
      expect(jsonEquals(1, "1"), isFalse);
    });

    test("deep values and type mismatches", () {
      expect(
        jsonEquals(
          {
            "p": {
              "a": [
                1,
                {"b": true},
              ],
            },
          },
          {
            "p": {
              "a": [
                1,
                {"b": true},
              ],
            },
          },
        ),
        isTrue,
      );
      expect(jsonEquals({"a": 1}, [1]), isFalse);
      expect(jsonEquals(<Object?>[], <String, Object?>{}), isFalse);
      expect(jsonEquals("a", "b"), isFalse);
    });
  });
}
