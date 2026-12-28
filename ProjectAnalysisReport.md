# 📑 Project Analysis Report: robin-map

🎯 **Goal:** to analyze the quality, correctness, and memory behavior of the `tsl::robin_map` library (robin-map) with several complementary methods, to compare the findings of the different tools, and to draw conclusions about the strong and weak points of the library.

The report summarizes the individual analyses. Every analysis has its own document with the details, the configuration, and the instructions for reproduction. This report presents the results side by side and connects them.

---

## 📦 1. Subject of the analysis

Robin-map is a header-only C++ library that implements a hash map (`tsl::robin_map`) and a hash set (`tsl::robin_set`) with open addressing and robin hood hashing. The library is written for speed and for a compact layout of data in memory, and its interface is close to `std::unordered_map` and `std::unordered_set`. The code of the library is in four headers (`robin-map/include/tsl/`): `robin_hash.h`, `robin_map.h`, `robin_set.h`, and `robin_growth_policy.h`. The analyzed commit of the branch `master` is `91362aab8f2c63ef90bf7c21fb2c3283ded5ae48`.

The analyses were chosen to cover different kinds of risk:

| Analysis | Tool | Type | Question that it answers |
| --- | --- | --- | --- |
| Static analysis 1 | Cppcheck | Static, defects | Does the code contain suspicious constructs or definite bugs? |
| Static analysis 2 | Clang-tidy | Static, defects and style | The same question, with a real C++ front end and a broader set of checks |
| Fuzzing | libFuzzer, ASan, UBSan | Dynamic, random input | Does the deserialization survive corrupted input? |
| Complexity | Lizard | Static, metrics | Which functions are structurally complex and hard to test? |
| Tests and coverage | Boost.Test, gcov, lcov | Dynamic, tests | How much of the code do the tests execute, and what is missing? |
| Memory profiling | Valgrind Massif | Dynamic, memory | How much heap memory does the map use compared to `std::unordered_map`? |

---

## ⚙️ 2. Methodology and reproduction

Every analysis has a script that can be run from the repository root. The results are written into the `results/` directory of the analysis.

| Analysis | Script | Main dependencies |
| --- | --- | --- |
| Cppcheck | `cppcheck/run_cppcheck.sh` | `cppcheck`, <code>python3&#8209;pygments</code> |
| Clang-tidy | `clang_tidy/run_clang_tidy.sh` | `clang`, `clang-tidy`, CMake, Boost.Test |
| Fuzzing | `fuzzing/run_fuzzing.sh` | `clang++-18` |
| Lizard | `lizard/run_lizard.sh` | Python 3 (`venv`) |
| Tests and coverage | `unit_tests/run_tests_with_coverage.sh` | `g++`, CMake, Boost.Test, `lcov` 2.0 or newer |
| Massif | `valgrind/massif/run_massif.sh` | `valgrind`, `g++` |

The static tools were run with strict settings, to surface as many candidates as possible, and every group of findings was then reviewed manually and classified as a real problem, a minor improvement, or a false positive. The thresholds and the options of every tool are explained in the document of the analysis.

---

## 📊 3. Results of the individual analyses

This section summarizes the result of every analysis in the order of the table in section 1: Cppcheck (section 3.1), clang-tidy (3.2), fuzzing (3.3), Lizard (3.4), tests and code coverage (3.5), and Massif (3.6). The exact numbers, the configuration, and the manual review of the findings are in the document of each analysis.

### 🛡️ 3.1 Static analysis - Cppcheck

Cppcheck was run on the headers alone and on the headers together with the tests, because it examines templates in depth only when they are instantiated.

| Analysis | error | warning | performance | style | information | Total |
| --- | --- | --- | --- | --- | --- | --- |
| Headers only | 0 | 2 | 73 | 16 | 1 | 92 |
| Headers with tests | 1 | 313 | 86 | 90 | 1 | 491 |

In the header analysis there are no errors. The two warnings (`uninitMemberVar` in `bucket_entry`) are false positives by design: the member `m_value` is raw storage whose value is created with placement new only when a bucket is filled, so initializing it in the constructor would be wrong. The 58 inconclusive `passedByValue` findings (integers and iterators) are mostly false positives. Real but minor improvements are five local variables that shadow member functions (`shadowFunction`) and nine postfix operators on non-primitive types (`postfixOperator`). The single `error` of the second analysis (`unknownMacro`) comes from a Boost.Test macro in a test file and is a limitation of the tool. The large number of findings in the second analysis comes from the instantiation of templates and from the test sources, because every instantiation is reported separately.

### ✨ 3.2 Static analysis - Clang-tidy

Clang-tidy was run through the five test sources, so that it sees the templates with concrete types. It reported 372 unique findings in the library headers, from 32 different checks, with no compilation errors and no finding of the Clang Static Analyzer. More than 80% of the findings (307 of 372) belong to four stylistic checks: missing `[[nodiscard]]` (188), type traits (61), pointer arithmetic (45), and `auto` (13). The first two (`[[nodiscard]]` and type traits) depend on the C++ standard that the library has to support, and the pointer arithmetic follows from the design of the hash table.

The checks that can point at defects (`bugprone-*`) produced 7 findings, and none of them is a defect. The most notable one is `bugprone-use-after-move` in `robin_hash.h:207-208`, which is a false positive caused by a partial move: the move constructor of `bucket_entry` moves only the base class (an integer hash) and then reads other members.  The narrowing conversion in `robin_growth_policy.h:237` is technically correct but has no practical effect, and `sizeof(value_type)` in `robin_hash.h:324` is intentional. Other notable findings are two adjacent `float` parameters in the constructor of `robin_hash` (the load factors, which can be swapped without a compiler error) and the cognitive complexity of `deserialize_impl` (43, with the threshold 25).

### 🐉 3.3 Fuzzing - libFuzzer

The fuzzer (libFuzzer with AddressSanitizer and UndefinedBehaviorSanitizer) gives random and mutated bytes to the deserialization of `tsl::robin_map<int32_t, int32_t>` with the stored hash. It needs no hand-written test cases: only a harness is written by hand, and a seed corpus of 8 valid serialized maps makes it reach the deeper code faster. The program is built so that it stops at the first problem, so the fuzzer did not use the whole 60 seconds.

The fuzzer found one problem within the first seconds: **undefined behavior in `robin_hash::max_load_factor` (`robin_hash.h:1070`)**.

- `std::clamp` returns a `NaN` value unchanged, because every comparison with `NaN` is false. The stored maximum load factor is therefore `NaN`, and the product `float(bucket_count()) * NaN` is converted to `size_type` (`unsigned long`). This conversion is undefined behavior according to the C++ standard.
- The input that caused the problem has the header of a serialized map in which the maximum load factor is stored as the bytes `ff ff ff ff`. The other fields were also changed by the mutations of the fuzzer.
- The same line is reached by two public paths: by the deserialization of such data, and by a direct call of the public function `max_load_factor(float)` with `NaN`. The library never writes `NaN` itself, but it does not reject it either. It is relevant wherever data from an untrusted source is deserialized.
- Our unit tests check load factors outside the allowed range, but not `NaN`. A possible fix is to reject `NaN` explicitly (for example with `std::isnan`) or to write the range check so that `NaN` fails it.

During the run, the coverage of the fuzzer grew from 122 to 152 of 411 counters, with 25 inputs in the corpus.

### 🦎 3.4 Complexity - Lizard

Lizard measured 338 functions in four headers (2101 lines of code). The library is structurally simple: the average cyclomatic complexity (CCN) is 1.4, and an average function has 4.5 lines of code. With the thresholds CCN 10, length 100, and 5 parameters, only 4 functions (about 1.2%) produced a warning.

| Function | Metric that exceeds the threshold |
| --- | --- |
| `robin_hash::deserialize_impl` (`robin_hash.h:1445`) | CCN 19, length 116 lines |
| `robin_hash::robin_hash`, `robin_map::robin_map`, `robin_set::robin_set` | 6 parameters each |

`deserialize_impl` is the only function that is really complex. The complexity comes from the validation of external input (version, load factors, bucket count) and from two deserialization modes that live in one function. The three constructors are flagged only for the number of parameters, which follows from the interface that is compatible with the standard containers, so they are not a defect.

### 🧪 3.5 Tests and code coverage

The test suite of the project (Boost.Test) consists of 133 test cases with 334,012 assertions, and all of them pass. The tests use many types of keys and values and all growth policies, and the internal assertions of the library are active. Coverage was measured with `gcov` and `lcov` only for the library headers.

The existing tests serialize and deserialize only valid data. To close this gap, four own tests were written (4 test cases, 42 assertions, all pass). They check that `std::runtime_error` is thrown for an unsupported version, for a minimum load factor below the range, for a maximum load factor above the range, and for a bucket count that does not match the growth policy.

| Measure | Only the tests of the project | With our tests |
| --- | --- | --- |
| Lines | 96.4% (875 of 908) | 96.7% (879 of 909) |
| Functions | 93.4% (2670 of 2860) | 93.3% (2676 of 2869) |

Our tests covered exactly the four target lines (the covered lines grew from 875 to 879). The percentage of functions is slightly lower, because the new instantiations of the templates add functions that are never executed. Of the 30 lines that remain uncovered, 20 are special member functions of `bucket_entry` that the library never calls, and 2 are error branches of `numeric_cast` that cannot be reached on a 64-bit system, because the conversion from `std::uint64_t` to `size_type` never changes the value. The remaining lines include two `gcov` artifacts (the call of `std::clamp` in the load factor setters, which was executed) and one defensive branch for a very bad hash function (`robin_hash.h:1299`).

### 📊 3.6 Memory profile - Massif

Massif measured the heap memory of `tsl::robin_map` and `std::unordered_map` in the same workload: the insertion of 1,000,000 pairs of two 64-bit integers, the erasure of the first 500,000 elements, and the destruction of the map.

| Map | Peak total | Requested by the program | Extra (allocator) |
| --- | --- | --- | --- |
| `tsl::robin_map` | 72.1 MiB | 72.07 MiB | 0.008 MiB |
| `std::unordered_map` | 49.3 MiB | 34.0 MiB | 15.3 MiB |

- The peak of `tsl::robin_map` (about 46% higher) is temporary. It appears during the last rehashing, when the old array of buckets (24 MiB) and the new array (48 MiB) exist at the same time. After that, the map uses 48 MiB, which is about 50 bytes per element, about the same as `std::unordered_map`.
- `std::unordered_map` spends almost a third of its memory (15.3 MiB) on the bookkeeping of the allocator, because it allocates every element separately. `tsl::robin_map` keeps all elements in one array and has practically no such overhead.
- The erasure of half of the elements does not reduce the memory of `tsl::robin_map`. The table shrinks only on a later insertion, and only if the load factor has fallen below the minimum load factor (0 by default, so by default never). The whole array is freed when the map is destroyed. In `std::unordered_map` every erased element frees its node, so the heap falls from 49.3 MiB to 30.1 MiB after the erasure.
- The result depends on the number of elements, because the memory of `tsl::robin_map` grows in steps (the size of the table is a power of two).

---

## 🔗 4. Findings that several analyses share

The most valuable conclusions come from places where independent tools point at the same code.

| Place | Findings of the tools |
| --- | --- |
| `deserialize_impl` (`robin_hash.h:1445`) | **Lizard**: CCN 19 and 116 lines. **Clang-tidy**: cognitive complexity 43. **Coverage**: the 4 branches that reject invalid input were not covered by the tests of the project (our tests cover them now). **Fuzzing**: the problem with `NaN`, found through `max_load_factor`, which `deserialize_impl` calls with the stored value. |
| Constructor of `robin_hash` (`robin_hash.h:530`) | **Lizard**: 6 parameters. **Clang-tidy**: two adjacent `float` parameters that can be swapped. |
| `bucket_entry` (`robin_hash.h:171-231`) | **Cppcheck** and **clang-tidy**: `m_value` is not initialized (a false positive by design). **Clang-tidy**: use after move (a false positive caused by a partial move). **Coverage**: the move constructor and the copy assignment operator (20 lines) are never executed. |
| `robin_set.h:601` | **Cppcheck** (`useStlAlgorithm`) and **clang-tidy** (`use-anyofallof`): a raw loop could be replaced by an STL algorithm. |

The function `deserialize_impl` is the central finding of the whole analysis. It is the most complex function of the library, it parses data from an external source, its rejection branches were not covered by the existing tests, and the dynamic analysis found a real defect in the code that it calls. Complexity, missing tests, and a defect meet in the same place.

A second observation concerns the way in which the defect was found. Our unit tests check the values of the load factors outside of the allowed range, which covers the expected invalid input. The fuzzer found the case that a human tester does not think of: a floating-point value that is not a number, which passes every comparison. The two methods complement each other.

A third observation is that the defect in `max_load_factor` was reported by none of the static tools (Cppcheck and clang-tidy together produced 464 findings in the headers, none of them on this line). A static tool reasons about the shape of the code, and a conversion of a float to an integer is not suspicious by itself, so the tools could not know that a value can be `NaN`. The value comes from the input of the program, and only the dynamic analysis with a sanitizer, which executed the code with such a value, could show the undefined behavior.

---

## ✅ 5. Conclusions

- 🟢 The library is of good quality. Its structure is simple (average CCN 1.4), the static tools found no definite error in the headers, the 133 tests of the project pass with 96.4% of line coverage, and 96.7% together with our four tests, and the internal assertions are active during the tests.
- 🟢 Most of the static findings (Cppcheck 92, clang-tidy 372) are stylistic suggestions, false positives that follow from the design (raw storage in `bucket_entry`, integer parameters passed by value), or suggestions that depend on the C++ standard.
- 🔴 The function `deserialize_impl` is the weak point of the library. It is complex, and its checks of the load factors do not reject `NaN`, which causes undefined behavior in `max_load_factor` (`robin_hash.h:1070`). The same line is reached by a direct call of `max_load_factor(NaN)`, so the problem matters for data from an untrusted source and for any caller that passes `NaN`.
- 🟡 For memory, `tsl::robin_map` uses about as much as `std::unordered_map` in the steady state (about 50 bytes per element in this workload), but it needs a temporary peak during rehashing (72.1 MiB against 49.3 MiB) and it does not release memory when elements are erased.
- 🟡 Our own tests increased the coverage of the code that handles invalid input, but they check only values outside of the allowed range, not `NaN`. The remaining uncovered lines are mostly code that the library never calls or that cannot be reached on a 64-bit system.

### 🛠️ Recommendations

1. Reject `NaN` in `max_load_factor` and `min_load_factor`, either with `std::isnan` or with a check written so that `NaN` fails it, and add a regression test with the bytes `ff ff ff ff` in the field of the load factor.
2. Refactor `deserialize_impl`: move the reading and the validation of the header into a separate function, and split the two modes into two functions.
3. Rename the local variables that shadow member functions (`bucket_count`, `min_load_factor`, `max_load_factor`) and use the prefix `++` for iterators.
4. Run the fuzzer longer and repeat it after `NaN` is fixed or excluded from the inputs, because the run stopped at the first problem and other problems may exist behind it.

---

## ⚠️ 6. Limitations

- The static tools do not understand the full semantics of templates and macros, so every finding was classified manually, and some classifications still depend on checking the source code.
- The fuzzer covers only the deserialization (and the use of the deserialized map), and its run stopped at the first problem, so other problems may exist behind it.
- Coverage is measured only for the library headers, and lines that the library never calls cannot be reached through the public interface.
- The Massif measurement uses one workload (1,000,000 elements of 16 bytes). Other sizes of data and other types of keys give different ratios. The overhead of the allocator is the model that Valgrind uses, so a real allocator can have a different overhead.
