import "package:flutter_test/flutter_test.dart";
import "package:toxen/visualizers/particles/particle_random.dart";

void main() {
  test("Mulberry32 matches the harness's JavaScript", () {
    // `mulberry32(1234)` in `tool/toxen3_reference/harness/harness.ts`.
    const expected = [
      0.07329497812315822,
      0.7034119898453355,
      0.9028560190927237,
      0.9705493662040681,
      0.04096397617831826,
      0.11776310740970075,
      0.1617849813774228,
      0.8027570187114179,
      0.3989296858198941,
      0.12749109929427505,
    ];
    final random = Mulberry32(1234);
    expect([for (var i = 0; i < 10; i++) random.next()], expected);
  });

  test("Mulberry32 wraps the state at 32 bits", () {
    // `mulberry32(0xFFFFFFFF)` in JavaScript.
    final random = Mulberry32(0xFFFFFFFF).asRandom;
    expect(
      [random(), random(), random()],
      [0.8964226141106337, 0.189478256739676, 0.7156526781618595],
    );
  });
}
