extends TestCase


func test_reference_sequence() -> void:
	# Séquence de référence partagée avec tools/simlib.py (test_simlib.py).
	var r := SimRng.new(42)
	var got := []
	for i in 5:
		got.append(r.next_u32())
	eq(got, [11355432, 2836018348, 476557059, 3648046016, 3759983556])


func test_same_seed_same_sequence() -> void:
	var a := SimRng.new(123)
	var b := SimRng.new(123)
	for i in 1000:
		eq(a.next_u32(), b.next_u32())


func test_randf_range() -> void:
	var r := SimRng.new(7)
	for i in 10000:
		var x := r.randf()
		check(x >= 0.0 and x < 1.0, "randf hors [0,1) : %f" % x)


func test_zero_seed_is_valid() -> void:
	var r := SimRng.new(0)
	check(r.next_u32() != 0)
