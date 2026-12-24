# ✨ Clang-tidy Analysis

🎯 **Goal:** to apply a broad set of static checks (potential bugs, performance, modernization, readability, and coding guidelines) to the robin-map library, and to separate real problems from findings that are stylistic or follow from design decisions of the library.

Clang-tidy is a static analysis tool based on the Clang compiler. It parses the code with a real C++ front end, so it understands types, templates (after instantiation), and overload resolution much better than text-based tools.

---

## 📦 1. Dependencies

- `clang-tidy` and a `clang++` compiler
- CMake
- Boost.Test (`libboost-test-dev`)

```bash
sudo apt install clang clang-tidy cmake libboost-test-dev
```

---

## ▶️ 2. Reproduction

From the repository root run:

```bash
chmod +x clang_tidy/run_clang_tidy.sh
./clang_tidy/run_clang_tidy.sh
```

The script runs clang-tidy on each test source (`robin-map/tests/*.cpp`, 5 files) and writes the results into `clang_tidy/results/`:

| File | Content |
| --- | --- |
| `clang_tidy_full.txt` | Complete clang-tidy output for all test files |
| `clang_tidy_library.txt` | Unique findings located in the library headers |
| `clang_tidy_library_by_check.txt` | Number of findings per check |

---

## ⚙️ 3. Configuration

### 🧪 Why the analysis runs through the tests

The library is header-only. Clang-tidy needs a compilation database, and a compilation database contains entries only for translation units (`.cpp` files). The tests include the library and instantiate its templates, so clang-tidy also sees the template code with concrete types. The headers are included from several test files, so the same finding is reported several times and the duplicates are removed.

### ✅ Checks

All groups of checks were enabled for the first run: `bugprone-*`, `clang-analyzer-*`, `cppcoreguidelines-*`, `hicpp-*`, `modernize-*`, `performance-*`, and `readability-*`. After the first run, the results were reviewed and the checks that were not relevant for this analysis were disabled:

- `readability-uppercase-literal-suffix` and `hicpp-uppercase-literal-suffix`
- `modernize-use-trailing-return-type`
- `readability-identifier-length`

The results in this report were produced with the final configuration from [`.clang-tidy`](.clang-tidy).

The checks are grouped by prefix:

| Prefix | Content |
| --- | --- |
| `clang-analyzer-*` | The Clang Static Analyzer: path-sensitive checks for null dereferences, leaks, use after free, and similar defects |
| `bugprone-*` | Constructs that are likely to be bugs |
| `cppcoreguidelines-*`, `hicpp-*` | Rules from the C++ Core Guidelines and from the High Integrity C++ standard. Many checks exist under both names |
| `modernize-*` | Suggestions to use newer language features |
| `performance-*` | Constructs that are slower than necessary |
| `readability-*` | Readability and style |

Because many checks are aliases of each other, a single finding is often reported under several names, for example `[cppcoreguidelines-noexcept-swap, performance-noexcept-swap]`.

---

## 📊 4. Results

This section presents the results of running clang-tidy, with the configuration from section 3, on the library headers. Section 4.1 gives the overall numbers, section 4.2 reviews the findings that can point at defects, section 4.3 the findings that agree with the other tools, and section 4.4 the findings that are stylistic or depend on the C++ standard.

### 📋 4.1 Summary

| Measure | Value |
| --- | --- |
| Test files analyzed | 5 |
| Unique findings in the library headers | 372 |
| Compilation errors in the log | 0 |
| Different checks that reported findings | 32 |
| `clang-analyzer-*` findings | 0 |
| `bugprone-*` findings | 7 (4 distinct checks) |

> 💡 No finding comes from the Clang Static Analyzer. The checks that can point at defects (`bugprone-*`) produced only 7 findings. More than 80% of all findings (307 of 372) belong to four checks: missing `[[nodiscard]]` (188), type traits (61), pointer arithmetic (45), and `auto` (13).

### 🚨 4.2 Findings that point at possible defects

These findings were reviewed manually.

#### 1) `bugprone-use-after-move` (`robin_hash.h:207` and `208`)

Clang-tidy reports that `other` is used after it was moved. The lines are in the move constructor of `bucket_entry` (lines 203-214), which starts with `bucket_hash(std::move(other))`, and then reads `other.m_last_bucket` and calls `other.empty()`.

⚖️ **Assessment: most likely a false positive caused by a partial move.** `std::move(other)` in the initializer moves only the base class `bucket_hash`. Judging by the findings at lines 119-138, that base class holds at most a truncated hash of the type `truncated_hash_type`, which is an `unsigned int`, so moving it is the same as copying an integer. The members `m_last_bucket` and `m_dist_from_ideal_bucket` and the value belong to `bucket_entry` and were not moved. The call `other.empty()` is also needed, because it decides whether the value has to be moved. Clang-tidy tracks the variable `other` as a whole and cannot distinguish the moved base class from the other members. [TODO: open `robin_hash.h` lines 119-140 and confirm what the base class `bucket_hash` contains.]

- This constructor is never executed by the tests (see the coverage analysis), and its comment says that it is "never really used", but is needed to support move-only types.

#### 2) `bugprone-narrowing-conversions` (`robin_growth_policy.h:237`)

A constant of value 18446744073709551615 (the maximum `unsigned long`) is converted to `double`.

⚖️ **Assessment: false positive.** This value cannot be represented exactly in a `double` (a 64-bit double has a 53-bit mantissa), so it is rounded to 2^64. The finding is located in the class `mod_growth_policy`. The converted value is used only to compute `MAX_BUCKET_COUNT`, which is the upper bound on the bucket count returned by `max_bucket_count()`. Rounding to 2^64 shifts this bound by a negligible amount, and the bound is unreachable in practice.

#### 3) `bugprone-sizeof-expression` (`robin_hash.h:324`)

Clang-tidy reports a suspicious use of `sizeof(A*)` (the size of a pointer to an aggregate).

⚖️ **Assessment: false positive.** Line 324 declares the raw storage buffer `m_value` as `alignas(value_type) unsigned char m_value[sizeof(value_type)]`. The buffer holds a single `value_type` object, which is constructed with placement new in `set_value_of_empty_bucket` and destroyed manually in `destroy_value`. Because `value_type` is a template parameter, the warning appears only for instantiations where `value_type` is a pointer to an aggregate. In that case the size of the pointer is exactly what is intended, since the buffer must store a value of that pointer type. Using the size of the pointed-to type would be wrong. 

#### 4) `bugprone-easily-swappable-parameters` (3 findings)

| Location | Function |
| --- | --- |
| `robin_hash.h:270` | `set_value_of_empty_bucket` |
| `robin_hash.h:284` | `swap_with_value_in_bucket` |
| `robin_hash.h:532` | constructor of `robin_hash`: two adjacent `float` parameters |

⚖️ **Assessment: low-risk finding.** Only the constructor finding (line 532) deserves attention. The other two findings (lines 270 and 284) are not significant: both functions are internal helpers of the bucket class, called only from within the library, so a mix-up of their arguments is not a realistic risk.    

The two adjacent float parameters (`min_load_factor`, `max_load_factor`) can be swapped by a caller without a compile error. The constructor does not compare the two values, but it passes each one to its own setter, which clamps it to a fixed range: the minimum to [0.0, 0.15] and the maximum to [0.2, 0.95]. The ranges do not overlap, so a swapped pair is silently clamped into a valid state (min < max always holds). No exception, undefined behavior, or invariant violation can result. The only effect is that the table may use different load factors than the caller intended.    

This is the same constructor that Lizard reported for having 6 parameters ([`Lizard.md`](../lizard/Lizard.md)). The long parameter list is what makes such a swap possible, but `robin_hash` is an internal class, so the practical risk is low. 

#### 5) `readability-function-cognitive-complexity` (`robin_hash.h:1445`)

The function `deserialize_impl` has a cognitive complexity of 43, while the threshold is 25.

⚖️ **Assessment:** this is the same function that Lizard reported with a cyclomatic complexity of 19 and a length of 116 lines (see [`Lizard.md`](../lizard/Lizard.md)). The two tools use different metrics, but both identify `deserialize_impl` as the most complex function of the library.

### 🤝 4.3 Findings that agree with the other tools

Several findings point to the same lines as the findings of the other tools used in this analysis. That independent tools agree makes these places more significant.

| Place | clang-tidy | Other tool |
| --- | --- | --- |
| `robin_hash.h:171`, `178` (`bucket_entry`) | `pro-type-member-init`: `m_value` is not initialized | Cppcheck `uninitMemberVar` (the only two `warning` findings in the header analysis) |
| `robin_hash.h:178`, `450` | `hicpp-explicit-conversions` | Cppcheck `noExplicitConstructor` |
| `robin_hash.h:530` (constructor of `robin_hash`) | `pro-type-member-init` (three members) and `easily-swappable-parameters` (two `float` parameters) | Lizard: the same constructor has 6 parameters |
| `robin_hash.h:1445` (`deserialize_impl`) | `function-cognitive-complexity`: 43 | Lizard: CCN 19 and 116 lines |
| `robin_set.h:601` | `readability-use-anyofallof`: replace the loop by `std::all_of` | Cppcheck `useStlAlgorithm` |
| `robin_growth_policy.h:400` (`prime_growth_policy::max_bucket_count`) | `convert-member-functions-to-static` | Cppcheck `functionStatic` |
| `robin_hash.h:207`, `208` | `bugprone-use-after-move` | Cppcheck `accessMoved` in the analysis with tests [TODO: verify the location] |

### 🎨 4.4 Findings that are stylistic or depend on the C++ standard

The tests are compiled with C++17 (`cxx_std_17` in `robin-map/tests/CMakeLists.txt`), so the checks that suggest C++14 and C++17 features are apply. The suggestions are not defects. The library requires C++17 (its README states that the code should work with any C++17 standard-compliant compiler, and C++11 support was dropped in an earlier release), so the suggestions below are valid style improvements, but they have no effect on behavior.

- **`modernize-use-nodiscard` (188 findings)** suggests marking functions that only return a value (`find`, `count`, `contains`, `size`, `empty`, `begin`, `end`, and similar) with `[[nodiscard]]`, so that the compiler warns when the result is ignored. The attribute is available since C++17.
- **`modernize-type-traits` (61 findings)** proposes `std::trait_t<T>` and `std::trait_v<T>` instead of `typename std::trait<T>::type` and `std::trait<T>::value`. The shorter forms were added in C++14 (`_t`) and C++17 (`_v`).
- **`modernize-concat-nested-namespaces` (2 findings)** suggests writing `namespace tsl::rh { ... }` instead of the nested form `namespace tsl { namespace rh { ... } }`. The short form is available since C++17.
  
---

## ✅ 5. Conclusions

- 🟢 Clang-tidy reported 372 unique findings in the library headers, and none of them is a compilation error or a finding of the Clang Static Analyzer.
- 🟢 More than 80% of the findings are stylistic or follow from the design of the library.
- 🟢 Only 7 `bugprone-*` findings were reported. The one that deserves the most attention is `bugprone-use-after-move` in `robin_hash.h:207-208`, which is most likely a false positive caused by a partial move in the move constructor of `bucket_entry`.
- 🔴 The function `deserialize_impl` is reported by two independent tools (Lizard and clang-tidy cognitive complexity), and it is the best candidate for refactoring. The constructor of `robin_hash` is reported by Lizard and by clang-tidy, because it has many parameters, two of which (the load factors) are of the same type and can be swapped by mistake.
