class_name TestCase
extends RefCounted
## Çok küçük bir test çatısı (ek bağımlılık gerekmesin diye).
## test_*.gd dosyalarındaki test_* fonksiyonları tests/run_tests.gd ile çalışır.

var failures: Array[String] = []
var checks := 0
var current_test := ""


func assert_true(value: bool, message := "") -> void:
	checks += 1
	if not value:
		failures.append("%s: beklenen true. %s" % [current_test, message])


func assert_false(value: bool, message := "") -> void:
	assert_true(not value, message)


func assert_eq(actual: Variant, expected: Variant, message := "") -> void:
	checks += 1
	if typeof(actual) != typeof(expected) or actual != expected:
		failures.append("%s: beklenen <%s>, gelen <%s>. %s" % [current_test, str(expected), str(actual), message])


func assert_almost(actual: float, expected: float, epsilon := 0.01, message := "") -> void:
	checks += 1
	if absf(actual - expected) > epsilon:
		failures.append("%s: beklenen ~%f, gelen %f. %s" % [current_test, expected, actual, message])


func temp_path(name: String) -> String:
	return "user://test_tmp_" + name
