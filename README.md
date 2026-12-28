# 🔍 Robin-map Software Verification Analysis

This repository contains a software verification analysis of the open-source **robin-map** project. It is part of the *Software Verification* course at the *Faculty of Mathematics, University of Belgrade* 📚🎓.

## 🏗️ Analyzed Project
Robin-map is a header-only C++ library that provides fast hash maps and hash sets (`tsl::robin_map`, `tsl::robin_set`, `tsl::robin_pg_map`, `tsl::robin_pg_set`) based on open-addressing and linear robin hood hashing with backward shift deletion to resolve collisions. Its interface is close to that of `std::unordered_map` and `std::unordered_set`.

|                 |                                              |
| --------------- | -------------------------------------------- |
| 🔗 Repository      | https://github.com/Tessil/robin-map          |
| 🌿 Analyzed branch | `master`                                     |
| 📌 Analyzed commit | `91362aab8f2c63ef90bf7c21fb2c3283ded5ae48`   |
| 📂 Local reference | Git submodule in `robin-map/`                |
| 💻 Language        | C++17                                        |
| 📄 License         | MIT                                          |

The analyzed source is referenced as a Git submodule. Clone this repository with its submodule by running:

```bash
git clone --recurse-submodules git@github.com:MATF-Software-Verification/2026_Analysis_robin-map.git
```

If the repository has already been cloned without the submodule, initialize it with:

```bash
git submodule update --init --recursive
```

## 📌 Requirements for Reproduction

Reproducing all committed analyses requires a Linux environment (Ubuntu 24.04 was used) with:

- 🐙 Git with submodule support;
- ⚙️ CMake 3.10 or newer;
- 🔧 G++ with C++17 support, including `gcov` (GCC 13.3 was used);
- ✨ Clang-tidy 18;
- 🛡️ Cppcheck 2.13, with `cppcheck-htmlreport` and `python3-pygments` for the HTML reports;
- 🐉 Clang/LLVM 18, including `clang++`, the sanitizers, and the libFuzzer runtime;
- 🧪 Boost.Test (`libboost-test-dev`);
- 📝 Lcov 2.0 or newer, including `genhtml`;
- 📊 Valgrind with the Massif tool (and `ms_print`);
- 🐍 Python 3 with the `venv` module. Lizard 1.21.2 is installed automatically into a virtual environment (`.venv/`) by its script.

On Ubuntu, the dependencies can be installed with:

```bash
sudo apt install git build-essential cmake libboost-test-dev lcov \
  clang clang-tidy valgrind cppcheck python3-pygments python3-venv
```

## 🛠️ Tools Used

| Tool                                      | Scope                                                                         | Result                                              | Reproduction instructions                                          |
| ----------------------------------------- | ----------------------------------------------------------------------------- | --------------------------------------------------- | ------------------------------------------------------------------ |
| ✨ Clang-tidy                             | Static analysis and style checks of the library headers                       | 372 findings in the headers, none from the Clang Static Analyzer | [`clang_tidy/ClangTidy.md`](clang_tidy/ClangTidy.md)               |
| 🛡️ Cppcheck                               | Library headers (<code>robin&#8209;map/include</code>), alone and together with the tests      | 92 findings in the headers, no errors               | [`cppcheck/Cppcheck.md`](cppcheck/Cppcheck.md)                     |
| 🐉 LibFuzzer with AddressSanitizer and UndefinedBehaviorSanitizer | Deserialization of tsl::robin_map from random and mutated bytes, followed by the use of the resulting map | 1 real defect: NaN passes the load factor checks and causes undefined behavior in `max_load_factor` (`robin_hash.h:1070`) | [`fuzzing/Fuzzing.md`](fuzzing/Fuzzing.md)                         |
| 🦎 Lizard                                 | Structural complexity of the library headers                                  | 4 warnings in 338 functions, only `deserialize_impl` is complex | [`lizard/Lizard.md`](lizard/Lizard.md)                             |
| 🧪 Boost.Test tests with lcov coverage    | Hash maps and sets, iterators, erasure, rehashing, growth policies            | 133 test cases of the project and 4 own test cases, all pass; 96.7% line coverage (96.4% without our tests) | [`unit_tests/Tests.md`](unit_tests/Tests.md) |
| 📊 Valgrind Massif                        | Heap usage of `tsl::robin_map` and `std::unordered_map` on the same workload  | Peak heap of 72.1 MiB against 49.3 MiB for `std::unordered_map`; the peak is temporary, in the steady state both use about 50 bytes per element | [`valgrind/massif/Massif.md`](valgrind/massif/Massif.md)           |

Each tool has its own directory containing the results, instructions, and a script that reproduces them.

## ✅ Conclusions

- ✨ Clang-tidy reported 372 findings in the headers, none of them from the Clang Static Analyzer, and more than 80% are stylistic or follow from the design of the library. Only 7 are `bugprone-*` findings, and the most notable one (`bugprone-use-after-move` in `bucket_entry`) is a false positive caused by a partial move. The most complex function is `deserialize_impl` (cognitive complexity 43).
- 🛡️ Cppcheck reported 92 findings in the headers and no errors. The 2 warnings (`uninitMemberVar` in `bucket_entry`) are false positives by design, and most of the other findings are performance suggestions, mainly inconclusive `passedByValue` reports. The real but minor improvements are five local variables that shadow member functions and nine postfix operators.
- 🐉 The fuzzer found one real defect in the first seconds of the run: `NaN` passes the checks of the load factors, `std::clamp` does not change it, and its conversion to `unsigned long` in `max_load_factor` is undefined behavior. It is reachable through `deserialize` and through a direct call, and none of the static tools reported it.
- 🦎 Lizard reported 4 warnings in 338 functions. Only `deserialize_impl` is really complex (CCN 19, 116 lines), and it is the only refactoring candidate. The other three warnings are constructors with 6 parameters.
- 🧪 All 133 test cases of the project and our 4 test cases pass, and together they cover 96.7% of the lines and 93.3% of the functions of the headers. Our tests cover the four branches of `deserialize_impl` that reject invalid input, and most of the remaining uncovered lines are code that the library never calls.
- 📊 `tsl::robin_map` has a higher peak heap usage than `std::unordered_map` (72.1 MiB against 49.3 MiB), but the peak is temporary and appears only during the last rehashing. In the steady state both use about the same memory, and `tsl::robin_map` does not release memory when elements are erased.

📝 Detailed methodology, results and conclusions are recorded in [`ProjectAnalysisReport.md`](ProjectAnalysisReport.md).

## 👩‍💻 Author

- <a href="https://github.com/miona7">Miona Sretenović 1077/2026</a>
