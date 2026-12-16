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
- 🧪 Boost.Test (`libboost-test-dev`);
- 📝 Lcov 2.0 or newer, including `genhtml`;
- 🐉 Clang/LLVM 18, including `clang++`, the sanitizers, and the libFuzzer runtime;
- ✨ Clang-tidy 18;
- 📊 Valgrind with the Massif tool (and `ms_print`);
- 🛡️ Cppcheck 2.13, with `cppcheck-htmlreport` and `python3-pygments` for the HTML reports;
- 🐍 Python 3 with the `venv` module. Lizard 1.21.2 is installed automatically into a virtual environment (`.venv/`) by its script.

On Ubuntu, the dependencies can be installed with:

```bash
sudo apt install git build-essential cmake libboost-test-dev lcov \
  clang clang-tidy valgrind cppcheck python3-pygments python3-venv
```

## 🛠️ Tools Used

| Tool                                      | Scope                                                                         | Result                                              | Reproduction instructions                                          |
| ----------------------------------------- | ----------------------------------------------------------------------------- | --------------------------------------------------- | ------------------------------------------------------------------ |
| 🧪 Boost.Test tests with lcov coverage    | Hash maps and sets, iterators, erasure, rehashing, growth policies            | [TODO]                                              | [`unit_tests/Tests.md`](unit_tests/Tests.md)                       |
| 📊 Valgrind Massif                        | Heap usage of `tsl::robin_map` and `std::unordered_map` on the same workload  | [TODO]                                              | [`valgrind/massif/Massif.md`](valgrind/massif/Massif.md)           |
| 🐉 LibFuzzer with AddressSanitizer and UndefinedBehaviorSanitizer | Randomized sequences of map operations compared against `std::unordered_map` | [TODO]                | [`fuzzing/Fuzzing.md`](fuzzing/Fuzzing.md)                         |
| ✨ Clang-tidy                             | Static analysis and style checks of the library headers                       | 372 findings in the headers, none from the Clang Static Analyzer | [`clang_tidy/ClangTidy.md`](clang_tidy/ClangTidy.md)               |
| 🦎 Lizard                                 | Structural complexity of the library headers                                  | 4 warnings in 338 functions, only `deserialize_impl` is complex | [`lizard/Lizard.md`](lizard/Lizard.md)                             |
| 🛡️ Cppcheck                               | Library headers (`robin-map/include`), alone and together with the tests      | 92 findings in the headers, no errors               | [`cppcheck/Cppcheck.md`](cppcheck/Cppcheck.md)                     |

Each tool has its own directory containing the results, instructions, and a script that reproduces them.

## ✅ Conclusions

- 🧪 [TODO: conclusion about the tests and code coverage]
- 📊 [TODO: conclusion about Massif]
- 🐉 [TODO: conclusion about libFuzzer and the sanitizers]
- ✨ [TODO: conclusion about clang-tidy]
- 🦎 [TODO: conclusion about Lizard]
- 🛡️ [TODO: conclusion about Cppcheck]

📝 Detailed methodology, results and conclusions are recorded in [`ProjectAnalysisReport.md`](ProjectAnalysisReport.md).

## 👩‍💻 Author

- <a href="https://github.com/miona7">Miona Sretenović 1077/2026</a>
