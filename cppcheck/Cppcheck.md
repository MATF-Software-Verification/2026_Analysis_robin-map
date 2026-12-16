# 🛡️ Cppcheck Analysis

🎯 **Goal:** to find defects and suspicious constructs in the robin-map library with a static analyzer, and to separate real problems from false positives by reviewing the findings manually.

Cppcheck is a static analyzer for C and C++. It does not run the program. It reads the source code and looks for problems that compilers usually do not report, such as memory and resource leaks, out-of-bounds access, use of uninitialized variables, null pointer dereferences, dead or redundant code, and inefficient constructs. It is designed to produce relatively few false positives, but it does not understand the full semantics of templates and macros, so findings must be reviewed.

---

## 📦 1. Dependencies

- Cppcheck
- `python3-pygments`, which is needed by `cppcheck-htmlreport` (the tool that creates the HTML reports)

```bash
sudo apt install cppcheck python3-pygments
```

---

## ▶️ 2. Reproduction

From the repository root run:

```bash
chmod +x cppcheck/run_cppcheck.sh
./cppcheck/run_cppcheck.sh
```

The script runs Cppcheck on the headers of the library, and on the headers together with the tests. It writes the results into `cppcheck/results/` and opens both HTML reports in the browser.

| File | Content |
| --- | --- |
| `cppcheck_headers.txt` | Findings for the library headers (text) |
| `cppcheck_with_tests.txt` | Findings for the headers analyzed together with the tests (text) |
| `html_headers/index.html` | HTML report of the header analysis with links to the source code |
| `html_with_tests/index.html` | HTML report of the analysis of the headers together with the tests, with links to the source code |

---

## ⚙️ 3. Configuration

| Option | Meaning | Reason |
| --- | --- | --- |
| `--enable=all` | Enables all checks (warning, style, performance, portability, information, unused functions, missing includes) | By default only errors are reported |
| `--inconclusive` | Also reports findings Cppcheck is unsure about | Gives more candidates for manual review |
| `--std=c++17` | C++ standard | The library supports C++11 and newer. C++17 was chosen as a modern common standard |
| `--language=c++` | Treat the input as C++ | The headers have the `.h` extension, which could otherwise be taken for C |
| `-I robin-map/include` | Include path | Lets Cppcheck resolve the library's own headers |
| <code>&#8209;&#8209;suppress=missingIncludeSystem</code> | Do not report missing standard library headers | This is a limitation of the analysis setup, not a problem in the code |
| `--quiet` | Do not print the progress of the analysis | Less output |

### 🔁 Why two analyses

The library is header-only and template-based. Cppcheck checks template code in depth only when it is instantiated, so the headers alone give an incomplete picture. Therefore two analyses were run:

1. **Headers only** (`cppcheck_headers.txt`): the library code itself. This is the main analysis.
2. **Headers together with the tests** (`cppcheck_with_tests.txt`): the tests instantiate the templates, which gives Cppcheck more concrete code to examine. Findings located in the test files are not findings in the library.

### 📂 Passing headers explicitly

When Cppcheck is given a directory, it analyzes only source files (`.cpp`, `.cc`, and similar) and skips headers. Since the library contains only headers, the script passes all header files (`robin-map/include/tsl/*.h`) to Cppcheck one by one.

### 📶 Severity levels

| Severity | Meaning |
| --- | --- |
| `error` | A definite bug (for example a leak or an out-of-bounds access) |
| `warning` | Suspicious code that may be a bug |
| `style` | Stylistic issues and redundant code (for example unused functions or variables) |
| `performance` | Code that could run faster |
| `portability` | Code that may behave differently on different platforms |
| `information` | Informational messages |

Findings marked as *inconclusive* are cases in which Cppcheck is not sure. They are reported only with the option `--inconclusive`.

---

## 📊 4. Results

This section presents the results of running Cppcheck with the configuration from section 3. Section 4.1 gives the results for the headers only, section 4.2 the results for the headers together with the tests, and section 4.3 reviews the most important findings manually.

### 📋 4.1 Headers only

Cppcheck reported 92 findings in the library headers.

| Severity | Count |
| --- | --- |
| error | 0 |
| warning | 2 |
| performance | 73 |
| style | 16 |
| portability | 0 |
| information | 1 |
| **Total** | **92** |

> 💡 No `error` findings were reported. The single `information` finding (`checkersReport`) is not a finding about the code. It reports that 172 of 592 checkers were active during the analysis.

Findings by ID:

| ID | Count | Severity | Description |
| --- | --- | --- | --- |
| `passedByValue` | 58 | performance (inconclusive) | A parameter should be passed by const reference |
| `postfixOperator` | 9 | performance | Prefer prefix `++`/`--` for non-primitive types |
| `functionStatic` | 6 | performance (inconclusive) | A member function could be `static` |
| `shadowFunction` | 5 | style | A local variable has the same name as a function |
| `constParameterReference` | 3 | style | A reference parameter could be `const` |
| `noExplicitConstructor` | 2 | style | A one-argument constructor is not `explicit` |
| `uninitMemberVar` | 2 | warning | A member variable is not initialized in the constructor |
| `unusedFunction` | 2 | style | A function is never used |
| `unusedStructMember` | 2 | style | A class member is never used |
| `noConstructor` | 1 | style | A class with private members has no constructor |
| `useStlAlgorithm` | 1 | style | A raw loop could be replaced by an STL algorithm |
| `checkersReport` | 1 | information | Number of active checkers |

### 🧪 4.2 Headers together with the tests

When the headers are analyzed together with the test sources, Cppcheck reported 493 findings.

| Severity | Count |
| --- | --- |
| error | 1 |
| warning | 313 |
| performance | 86 |
| style | 90 |
| portability | 0 |
| information | 3 |
| **Total** | **493** |

> ⚠️ The single `error` finding is `unknownMacro` (`robin-map/tests/custom_allocator_tests.cpp:119`): Cppcheck does not know the Boost.Test macro `BOOST_AUTO_TEST_SUITE` and cannot parse the code around it. The macro is used in a test source, so it is not part of the library. It is a limitation of the analysis and not a defect of the library. Because of this error, the `checkersReport` message of this analysis says that critical errors occurred, instead of listing the number of active checkers.

Many findings are repeated, because Cppcheck reports a template once for every instantiation. For example, `functionStatic` is reported once for `power_of_two_growth_policy<2>::max_bucket_count`, once for `power_of_two_growth_policy<4>::max_bucket_count`, and once for the class template itself (all at line 143). This is why `functionStatic` has 19 findings with the tests, and 6 in the headers alone.

Findings by ID:

| ID | Count | Severity | Description |
| --- | --- | --- | --- |
| `duplInheritedMember` | 185 | warning | A member of a derived class has the same name as a member of its base class |
| `uninitMemberVar` | 116 | warning | A member variable is not initialized in the constructor |
| `noExplicitConstructor` | 67 | style | A one-argument constructor is not `explicit` |
| `passedByValue` | 58 | performance (inconclusive) | A parameter should be passed by const reference |
| `functionStatic` | 19 | performance (inconclusive) | A member function could be `static` |
| `accessMoved` | 12 | warning | A variable is accessed after it was moved |
| `postfixOperator` | 9 | performance | Prefer prefix `++`/`--` for non-primitive types |
| `shadowFunction` | 5 | style | A local variable has the same name as a function |
| `constParameterReference` | 3 | style | A reference parameter could be `const` |
| `knownConditionTrueFalse` | 2 | style | A condition is always true or always false |
| `noConstructor` | 2 | style | A class with private members has no constructor |
| `redundantInitialization` | 2 | style (inconclusive) | A variable is initialized and the value is overwritten before it is read |
| `toomanyconfigs` | 2 | information | A file has too many `#ifdef` configurations, so only some of them are checked |
| `unreadVariable` | 2 | style | A value is assigned to a variable but never read |
| `unusedStructMember` | 2 | style | A class member is never used |
| `constParameterCallback` | 1 | style | A parameter of a callback function could be `const` |
| `constVariableReference` | 1 | style | A reference variable could be `const` |
| `redundantAssignment` | 1 | style | A variable is assigned a value that is overwritten before it is read |
| `unusedFunction` | 1 | style | A function is never used |
| `useStlAlgorithm` | 1 | style | A raw loop could be replaced by an STL algorithm |
| `unknownMacro` | 1 | error | Cppcheck does not know a macro and could not parse the code |
| `checkersReport` | 1 | information | Number of active checkers |

The identifiers that appear much more often than in the first analysis (`duplInheritedMember`, `uninitMemberVar`, `noExplicitConstructor`, `accessMoved`) come from the instantiation of templates and from the test sources. [TODO: for each of these identifiers, check in which files the findings are located (`cut -d: -f1 cppcheck/results/cppcheck_with_tests.txt | sort | uniq -c | sort -rn`) and state whether they are in the library or in the tests.] [TODO: review the findings `accessMoved`, `knownConditionTrueFalse`, `redundantAssignment`, `redundantInitialization`, `unreadVariable`, and `unknownMacro`, and describe what they point to.]

### 🔍 4.3 Manual review of the findings

The review below follows the header-only analysis.

#### 1) `uninitMemberVar` in `bucket_entry` (`robin_hash.h:171` and `178`)

Cppcheck reports that the member `bucket_entry::m_value` is not initialized in the constructor. These are the only two `warning` findings in the header analysis.

⚖️ **Assessment: a false positive by design.** A bucket that is empty has no value. `m_value` is raw storage for the value of a bucket, and the value is constructed only when the bucket is filled, with placement new (`::new (static_cast<void*>(std::addressof(m_value))) value_type(...)`, for example in the copy constructor and in the move constructor). The accessors of the bucket read it through `reinterpret_cast`, and the destructor and `clear()` destroy the value only if the bucket is not empty. Initializing `m_value` in the constructors would be wrong. [TODO: confirm the declaration of `m_value` in `robin_hash.h` around lines 160-200.]

#### 2) `shadowFunction` (5 findings)

Local variables named `bucket_count`, `min_load_factor`, and `max_load_factor` hide member functions with the same names (`robin_hash.h:1417`, `1420`, `1423`, `1472`, `1473`). The findings at lines 1472-1473 are in `deserialize_impl` (the same function that was flagged by Lizard). There, a local `min_load_factor` is read from the stream, and the member function is then called explicitly through `this->min_load_factor(min_load_factor)`.

⚖️ **Assessment:** the code is correct because `this->` disambiguates the call, so this is **not a defect**. It is still a readability risk, because a later edit that drops `this->` would silently change the meaning. Renaming the locals would remove the finding. [TODO: check that lines 1417-1423 follow the same pattern.]

#### 3) `passedByValue` (58 findings)

Examples of the reported parameters are `dist_from_ideal_bucket`, `bucket_count`, `count_`, `pos`, `first`, `last`, and `hint`. All of the findings seen in the HTML report are marked as inconclusive.

⚖️ **Assessment:** these are mostly **false positives**. The parameters are integers and iterators, which are cheap to copy and are normally passed by value; passing them by const reference would not help and can even be slower. Cppcheck cannot be sure about the real types, because they come from templates and `typedef` declarations, which is why the findings are inconclusive. [TODO: check a few of them in the source and confirm the types.]

#### 4) `postfixOperator` (9 findings)

For example `robin_hash.h:845`, `1167`, `1175`, `1228`, `1238`, `1252`.

⚖️ **Assessment:** **technically correct, low impact**. Postfix `it++` on a non-primitive type creates a temporary copy of the iterator, while prefix `++it` does not. Compilers often optimize the copy away, so the effect is small, but the change is trivial. [TODO: confirm the iterator type in at least one of these places.]

#### 5) `functionStatic` (6 findings)

For example `power_of_two_growth_policy::max_bucket_count`, `mod_growth_policy::max_bucket_count`, and `bucket_entry_hash::bucket_hash_equal`.

⚖️ **Assessment:** **technically correct, but probably intentional**. The three growth policies have to expose the same interface, so functions that do not use any member are kept as ordinary member functions. [TODO: confirm.]

#### 6) `unusedStructMember` (2 findings) and `unusedFunction` (2 findings)

`robin_hash::DEFAULT_MAX_LOAD_FACTOR` and `DEFAULT_MIN_LOAD_FACTOR` are reported as never used, and the functions `mod` (`robin_growth_policy.h:315`) and `key` (`robin_hash.h:472`) as never called.

⚖️ **Assessment:** **most likely false positives**, because the library is analyzed without the code that uses it. The constants are public parts of the library interface, so users of the library are expected to read them. [TODO: check with `grep -rn DEFAULT_MAX_LOAD_FACTOR robin-map/include` whether they are used anywhere.]

#### 7) Other style findings

- `constParameterReference` (3 findings): `min_bucket_count_in_out` (`robin_growth_policy.h:192`) and `key_value` (`robin_map.h:105` and `119`). [TODO: open the code and check whether the parameters are really never modified. The name `in_out` suggests that the first one is meant to be modified in some growth policies, in which case the shared signature explains the finding.]
- `noExplicitConstructor` (2 findings): `bucket_entry` (`robin_hash.h:178`) and `robin_iterator` (`robin_hash.h:450`). [TODO: for the iterator, check whether the implicit conversion is intentional, for example for conversion from a non-const to a const iterator.]
- `noConstructor` (1 finding): `bucket_entry_hash<true>` (`robin_hash.h:128`). [TODO: check.]
- `useStlAlgorithm` (1 finding): `robin_set.h:601` suggests replacing a raw loop with `std::all_of` or `std::none_of`. This is a style suggestion and not a defect. [TODO: open the line and confirm.]

---

## ✅ 5. Conclusions

- 🟢 No `error` findings were reported in the library headers, and no portability problems. The 2 warnings (`uninitMemberVar` in `bucket_entry`) are false positives by design.
- 🟢 Most of the 92 findings are performance suggestions (73), of which 58 are inconclusive `passedByValue` reports that are very likely false positives, because the parameters are integers and iterators.
- 🟡 Real but minor improvements are possible: five local variables that shadow member functions (`shadowFunction`), and nine postfix operators on non-primitive types (`postfixOperator`).
- 🟡 Analyzing the headers together with the tests gives a much larger number of findings (493, dominated by `duplInheritedMember`, `uninitMemberVar`, and `noExplicitConstructor`), because every template instantiation is reported separately. The single `error` of this analysis (`unknownMacro`) is a limitation of the tool, not a defect of the library. [TODO: state how many findings are located in the library and how many in the tests.]
