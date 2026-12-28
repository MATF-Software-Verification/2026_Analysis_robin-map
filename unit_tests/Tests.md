# 🧪 Tests and Code Coverage

🎯 **Goal:** to run the existing test suite of robin-map, to add our own tests for the code that the existing tests do not cover, and to measure how much of the library code the tests execute.

The tests of the project are written with Boost.Test. Code coverage is measured with `gcov` (instrumentation built into the GCC compiler) and `lcov`, which collects the data and creates an HTML report. Coverage is measured only for the library headers (`robin-map/include/tsl/`), not for the tests themselves.

---

## 📦 1. Dependencies

- `g++` with C++17 support (including `gcov`) and CMake
- Boost.Test (`libboost-test-dev`)
- `lcov` 2.0 or newer (including `genhtml`)

```bash
sudo apt install build-essential cmake libboost-test-dev lcov
```

---

## ▶️ 2. Reproduction

From the repository root run:

```bash
chmod +x unit_tests/run_tests_with_coverage.sh
./unit_tests/run_tests_with_coverage.sh
```

The script builds both test programs (the tests of the project and our own tests from `unit_tests/tests/`) with coverage instrumentation, runs them, creates the coverage report for the library headers, and opens the HTML report in the browser. The results are written into `unit_tests/results/`:

| File | Content |
| --- | --- |
| `test_output.txt` | Output of the test run (number of passed test cases and assertions) |
| `coverage_summary.txt` | Summary of the coverage (percentage of lines and functions) |
| `html/index.html` | HTML report with the source code, where executed lines and lines that never ran are marked with different colors |

---

## ⚙️ 3. Configuration

### 🧰 Tests of the project

The tests are built with the CMake project from `robin-map/tests/CMakeLists.txt`. That project defines the test program `tsl_robin_map_tests`, which consists of five test files: `main.cpp`, `custom_allocator_tests.cpp`, `policy_tests.cpp`, `robin_map_tests.cpp`, and `robin_set_tests.cpp`. The project itself compiles the tests with C++17, with the options <code>&#8209;Wall &#8209;Wextra &#8209;Wold&#8209;style&#8209;cast &#8209;Werror</code> (every warning is an error), and with <code>&#8209;DTSL_DEBUG &#8209;UNDEBUG</code>, which turns on the internal assertions of the library (`tsl_rh_assert`), so the assertions are checked while the tests run.

For the measurement of coverage, the script adds the following options:

| Option | Meaning |
| --- | --- |
| <code>&#8209;DCMAKE_BUILD_TYPE=Debug</code> | A build for debugging, without optimization |
| `--coverage` | The compiler adds counters to the program: for every line of code it remembers how many times the line was executed |
| `-O0` | No optimization, so that every line of code really exists in the program and the counts are exact |

The coverage data is collected with `lcov --capture`, and only the files from `include/tsl/` are kept (<code>lcov &#8209;&#8209;extract</code>). The HTML report is made with `genhtml`. The error kind `mismatch` is ignored in the `lcov` and `genhtml` commands. For template functions, `gcov` reports different end lines of the same function, and `lcov` 2.x would stop because of it, although it does not affect the correctness of the numbers.

### ✍️ Our own tests
 
Our own tests are in `unit_tests/tests/`. They are compiled by the script directly with `g++` into a second test program (`custom_robin_map_tests`), with the same options as the tests of the project (<code>-std=c++17 -g -O0 &#8209;&#8209;coverage -DTSL_DEBUG -UNDEBUG</code>) and linked with `-lboost_unit_test_framework`. The program has its own `main` function, which Boost.Test generates. Both programs write their counters (`.gcda`) into the build directory, so `lcov` adds the coverage of both programs together.

---

## 📊 4. Results

This section presents the results of running the tests with lcov. Section 4.1 summarizes the test cases of the project and our own test cases, section 4.2 reports the line and function coverage overall and per file, before and after our tests were added, and section 4.3 reviews the lines that are still not covered.

### 📋 4.1 Tests

| Test program | Test cases | Assertions |
| --- | --- | --- |
| Tests of the project (`tsl_robin_map_tests`) | 133 (all passed) | 334012 (all passed) |
| Our own tests (`custom_robin_map_tests`) | 4 (all passed) | 42 (all passed) |

The tests of the project cover the following areas of the library:

- inserting elements (`insert`, `emplace`, `try_emplace`, `insert_or_assign`, inserting with a hint, and inserting a range);
- erasing (`erase` of one element and of a range, erasing inside a loop, and the combination insert-erase-insert);
- rehashing and the load factors (`rehash`, extreme values of the minimum and the maximum load factor, and the shrinking of the table);
- construction and assignment (copy, move, use of an object after it was moved, and swap);
- lookup and access (`at`, `contains`, `equal_range`, `operator[]` and modifying a value through an iterator);
- serialization and deserialization (an empty table, with the stored hash, and with a different hash);
- custom allocators and growth policies (separate test files).

The tests are run with several types of keys and values (integers, strings, move-only types, copy-only types, and types that refer to themselves) and with all growth policies of the library.

The tests of the project serialize and deserialize only valid data. Our own tests (the suite `test_deserialize_invalid_input`) cover this gap. They call `deserialize` of `tsl::robin_map<int, int>` with a mock deserializer that returns prepared bytes, and they check that `std::runtime_error` is thrown for the following invalid input:
 
| Test | Invalid input | Line of `deserialize_impl` |
| --- | --- | --- |
| `test_deserialize_invalid_version` | an unsupported version of the serialization protocol | 1453 |
| `test_deserialize_invalid_min_load_factor` | a minimum load factor below the allowed range | 1477 |
| `test_deserialize_invalid_max_load_factor` | a maximum load factor above the allowed range | 1486 |
| `test_deserialize_growth_policy_bucket_mismatch` | a bucket count that is not a power of two, although `hash_compatible` is true | 1529 |

### 📈 4.2 Code coverage

The results of the run with only the tests of the project (before our tests were added) are kept in the directory `unit_tests/baseline/`. The results with our tests are in `unit_tests/results/`.
 
Coverage before and after our tests were added:

| Measure | Only the tests of the project | With our tests |
| --- | --- | --- |
| Lines | 96.4% (875 of 908) | 96.7% (879 of 909) |
| Functions | 93.4% (2670 of 2860) | 93.3% (2676 of 2869) |

> 💡 Our four tests cover exactly the four target lines: the number of covered lines grew by 4 (875 to 879). The total number of lines grew by 1 and the number of functions by 9, because our tests instantiate the templates of the library with a new type (the mock deserializer), and `lcov` counts every instantiation separately. Three of the new functions are never executed, because every one of our tests ends with an exception before the buckets are read. This is why the percentage of functions is slightly lower (93.3%) even though more functions are covered (2676).
 
Coverage per file:
 
| File | Lines before | Lines after | Functions before | Functions after |
| --- | --- | --- | --- | --- |
| `robin_growth_policy.h` | 97.0% (65 of 67) | 97.0% (65 of 67) | 100% (76 of 76) | 100% (76 of 76) |
| `robin_hash.h` | 95.3% (614 of 644) | 95.8% (618 of 645) | 91.7% (2075 of 2262) | 91.6% (2080 of 2270) |
| `robin_map.h` | 100% (136 of 136) | 100% (136 of 136) | 99.3% (422 of 425) | 99.3% (423 of 426) |
| `robin_set.h` | 98.4% (60 of 61) | 98.4% (60 of 61) | 100% (97 of 97) | 100% (97 of 97) |

### 🔍 4.3 Manual review

Without our tests, 33 lines were not covered. With our tests, 30 lines are not covered: the 4 lines that reject invalid input are covered, and 1 new line appeared.

#### 1) Special member functions of `bucket_entry` that are never used (`robin_hash.h:203-232`, 20 lines)

The move constructor (lines 203-214) and the copy assignment operator (lines 216-232) of the class `bucket_entry` are never executed. The comment above the move constructor says that it is "never really used", but is needed because `resize` is called on an empty `std::vector<bucket_entry>` and because the library supports move-only types.

⚖️ **Assessment:** these functions are a required part of the interface of the class, but the library never calls them, so no test can reach them through the public interface of the hash table. The only way to execute them would be to test the internal class `bucket_entry` directly, which is not part of the public interface.

#### 2) Error branches of `numeric_cast` (`robin_hash.h:74` and `81`, 2 lines)
 
The lines that call `TSL_RH_THROW_OR_TERMINATE` in the function `numeric_cast` are never executed, although the function itself is called more than 400,000 times. These branches are reached only when a value cannot be converted safely into another type.
 
⚖️ **Assessment:** on a 64-bit system, `size_type` is an unsigned type of the same width as `std::uint64_t`, so the conversion never changes the value, and the signedness is the same. Therefore the two throws (the value changed after the conversion, and the signedness differs) cannot be reached, and no test can cover them. The first one could be reached only on a 32-bit platform, where `size_type` is narrower than the stored value.

#### 3) Rejection of invalid input in `deserialize_impl` (`robin_hash.h:1453`, `1477`, `1486`, `1529`, 4 lines)

These are the lines that throw an exception in `deserialize_impl` when the serialized data is not valid. The tests of the project never reach them, so we wrote our own tests for exactly these four lines (the suite `test_deserialize_invalid_input` in `unit_tests/tests/`). Each test calls `deserialize` of `tsl::robin_map<int, int>` with a mock deserializer that returns prepared bytes, and checks that `std::runtime_error` is thrown. All four tests pass (42 assertions), and the coverage report confirms that the four lines are now executed: the number of covered lines grew from 875 to 879.

| Line | Condition that causes the exception |
| --- | --- |
| 1453 | the protocol version in the data is not the supported one |
| 1477 | the stored minimum load factor is outside of the allowed range |
| 1486 | the stored maximum load factor is outside of the allowed range |
| 1529 | the growth policy gives a different bucket count than the stored one, although `hash_compatible` is true |

⚖️ **Assessment:** the existing tests serialize and deserialize valid data (with and without the stored hash, and with a different hash), but they never pass corrupted or mismatched data. Our tests close this gap by passing changed values (an unsupported version, load factors outside of the allowed range, and a bucket count that does not match the growth policy) and checking that the exception is thrown. They check values outside of the range, but not `NaN`, which passes the range checks of the load factors (see [`Fuzzing.md`](../fuzzing/Fuzzing.md)).

#### 4) Other lines that are never executed

| Location | Notes |
| --- | --- |
| `robin_growth_policy.h:218` | Throws an exception when the table cannot grow any more. |
| `robin_hash.h:545` | Throws an exception when the bucket count exceeds the maximum bucket count. |
| `robin_hash.h:1063`, `1068` | Not a real gap in the tests. The call of `std::clamp` in `min_load_factor` and `max_load_factor` is split over two lines, and `gcov` attributes the counter 0 to the first line, although the second line of the same statement and the rest of the functions were executed 823 times. |
| `robin_hash.h:1299` | Sets `m_grow_on_next_insert` when the distance of a displaced element from its ideal bucket exceeds `DIST_FROM_IDEAL_BUCKET_LIMIT` (8192). It is a defensive branch for a very bad hash function. With a normal hash function and the default maximum load factor (0.5) the distances stay small, so the tests never reach it. |

---

## ✅ 5. Conclusions

- 🟢 All 133 test cases of the project and our 4 test cases pass, and together they cover 96.7% of the lines and 93.3% of the functions of the library headers.
- 🟢 The tests of the project use many different types and all growth policies, and the internal assertions of the library are active while they run.
- 🟢 The existing tests used only valid serialized data. Our four tests cover the four branches of `deserialize_impl` that reject invalid input (an unsupported version, invalid load factors, and a growth policy that does not match the stored bucket count), the function that Lizard and clang-tidy marked as the most complex function of the library.
- 🟡 Of the 30 lines that are still not covered, 20 belong to special member functions of `bucket_entry` that the library never calls, and 2 to error branches of `numeric_cast` that cannot be reached on a 64-bit system. The remaining 8 lines include, for example, two `gcov` artifacts of the call of `std::clamp` (executed, but counted as not covered), one defensive branch for a very bad hash function (`robin_hash.h:1299`), and two branches that throw an exception when a bucket count is too large (`robin_growth_policy.h:218` and `robin_hash.h:545`).
