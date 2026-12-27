# 🐉 Fuzz Testing

🎯 **Goal:** to test the deserialization of `tsl::robin_map`, the code that reads data from an external source, with random and mutated input, and to find memory errors and undefined behavior that normal tests do not reach.

The fuzzer is built with libFuzzer (a part of Clang). The program is compiled with AddressSanitizer and UndefinedBehaviorSanitizer, which report every memory error and every undefined behavior as a crash. A fuzzer does not check whether a result is correct. It only finds crashes, memory errors, undefined behavior, timeouts, and out-of-memory conditions.

---

## 📦 1. Dependencies

- `clang++-18` (libFuzzer and the sanitizers are a part of Clang)

```bash
sudo apt install clang-18
```

---

## ▶️ 2. Reproduction

From the repository root run:

```bash
chmod +x fuzzing/run_fuzzing.sh
./fuzzing/run_fuzzing.sh
```

The script creates the starting inputs, builds the fuzzer, runs it for 60 seconds, and prints how many problematic inputs were found. The results are written into `fuzzing/results/`.

| File | Content |
| --- | --- |
| `fuzzing_log.txt` | Full output of libFuzzer and of the sanitizer |
| `crash-*` | The input that caused a crash (similarly `leak-*`, `timeout-*`, `oom-*`) |

The input that caused a problem can be run again with:

```bash
build/fuzzing/fuzz_deserialize fuzzing/results/crash-65158ea0d080008080dee2e4cd95db566b2c688e
```

---

## ⚙️ 3. Configuration

### 🧩 Files

| File | Purpose |
| --- | --- |
| `fuzz_common.h` | The map type and helpers shared by both programs |
| `fuzz_deserialize.cpp` | The fuzz harness (`LLVMFuzzerTestOneInput`) |
| `corpus_generator.cpp` | Creates the starting inputs (the seed corpus) |

### 🎯 The fuzzed map

The fuzzed type is `tsl::robin_map<std::int32_t, std::int32_t>` with the last template argument `StoreHash = true`, so that the fuzzer also reaches the code that reads and writes the stored hashes. The generator and the harness include the same header, so both use the same type and the same format of the bytes.

### 🧪 The harness

libFuzzer calls `LLVMFuzzerTestOneInput` many times, every time with a different array of bytes. The harness works as follows:

1. Empty inputs, and inputs whose element count or bucket count is larger than 16384 are skipped. Such inputs would only make the program allocate a huge amount of memory.
2. The first byte of the input chooses the mode: `hash_compatible` is false (the elements are inserted one by one) or true (the table is restored as it was saved). The remaining bytes are the serialized map.
3. A custom deserializer (`bytes_deserializer`) reads the values from the bytes instead of from a file. When there are no more bytes, it throws `out_of_data`.
4. `Map::deserialize` is called, and then the map is used (`exercise`): iteration over all elements, a lookup of every key, `emplace`, `erase`, and `clear`. In this way the sanitizers can detect a problem in a map that was built from corrupted data.
5. The exceptions `out_of_data` and `std::exception` are expected (too short input, rejected data, failed allocation), so they are ignored.

### 🌱 The seed corpus

A fuzzer works much better when it starts from valid inputs. The generator uses the real `serialize` function of the library to create maps with 0, 1, 10, and 100 elements. In the maps with 10 and 100 elements, every third element is erased, so that the table has empty buckets between the filled ones.

### 🔧 Options

The script uses the following options:

| Option | Meaning |
| --- | --- |
| `-std=c++17 -g -O1` | C++17, debug information (the reports show the lines of the code), and a light optimization |
| `-fsanitize=fuzzer` | libFuzzer, which generates the inputs and calls the harness |
| `-fsanitize=address` | AddressSanitizer: out-of-bounds access, use after free |
| `-fsanitize=undefined` | UndefinedBehaviorSanitizer: undefined behavior such as integer overflow and invalid shifts |
| `-fsanitize=float-cast-overflow` | Conversion of a floating-point value that does not fit into an integer (for example NaN), which is not a part of `undefined` in Clang |
| `-fno-sanitize-recover=all` | Stops the program at the first problem, so that the fuzzer saves the input that caused it |
| `ASAN_OPTIONS=allocator_may_return_null=1` | A very big allocation fails with an exception instead of stopping the program |
| `-max_total_time=60` | The fuzzer runs for 60 seconds |
| `-max_len=4096` | The maximal length of an input is 4096 bytes |
| `-rss_limit_mb=2048` | The fuzzer stops if the program uses more than 2048 MB |

---

## 📊 4. Results

This section presents the results of the fuzzing run. Section 4.1 summarizes the run: the seed corpus, the coverage, and the input that stopped the fuzzer. Section 4.2 describes the finding: the cause, the input that triggers it, a possible fix, and an assessment.

### 📋 4.1 Summary

The fuzzer started from 8 seed files (3192 bytes in total) and stopped at the first problem, because the program is built with <code>&#8209;fno&#8209;sanitize&#8209;recover=all</code>. It did not use the whole 60 seconds.

| Measure | Value |
| --- | --- |
| Exit status of the fuzzer | 1 (a problem was found) |
| Inputs that caused a problem | 1 |
| Coverage at the start (seed corpus) | 122 of 411 counters |
| Coverage when the problem was found | 152 of 411 counters, 25 inputs in the corpus (12610 bytes) |
| Input that caused the problem | `crash-65158ea0d080008080dee2e4cd95db566b2c688e` (128 bytes) |

### 🐞 4.2 Finding: NaN converted to an integer in `max_load_factor`

UndefinedBehaviorSanitizer reported:

```
robin-map/include/tsl/robin_hash.h:1070:34: runtime error: -nan is outside the range of representable values of type 'unsigned long'
```

The failing line is in `robin_hash::max_load_factor(float ml)`:

```cpp
void max_load_factor(float ml) {
    m_max_load_factor = std::clamp(ml, float(MINIMUM_MAX_LOAD_FACTOR), float(MAXIMUM_MAX_LOAD_FACTOR));
    m_load_threshold = size_type(float(bucket_count()) * m_max_load_factor);   // line 1070
    tsl_rh_assert(bucket_count() == 0 || m_load_threshold < bucket_count());
}
```

🔍 **Cause.** `std::clamp` returns the value unchanged when it is neither below the minimum nor above the maximum. Every comparison with `NaN` is false, so `std::clamp(NaN, min, max)` returns `NaN`. The value is stored in `m_max_load_factor`, the product `float(bucket_count()) * NaN` is `NaN`, and the conversion of `NaN` to `size_type` (`unsigned long`) is undefined behavior according to the C++ standard.

📥 **The input.** The input that caused the problem has the header of a serialized map in which the maximum load factor is stored as the bytes `ff ff ff ff`, which is a `NaN` value. The other fields were also changed by the mutations of the fuzzer (for example the minimum load factor is a tiny positive number, and the content of the buckets does not match the number of elements).

| Field | Bytes | Value |
| --- | --- | --- |
| Fuzzer mode | `00` | 0 (`hash_compatible` is false) |
| Version | `01 00 00 00 00 00 00 00` | 1 |
| Stored hash | `01 00` | 1 |
| Number of elements | `06 00 00 00 00 00 00 00` | 6 |
| Bucket count | `20 00 00 00 00 00 00 00` | 32 |
| Minimum load factor | `01 00 00 00` | a tiny positive number (about 1.4 · 10⁻⁴⁵), within the allowed range |
| Maximum load factor | `ff ff ff ff` | NaN |

💡 **Why the check in `deserialize_impl` does not stop it.** The checks of the stored load factors (lines 1475-1491) are comparisons with the allowed range (`max_load_factor < MINIMUM_MAX_LOAD_FACTOR || max_load_factor > MAXIMUM_MAX_LOAD_FACTOR`). Both comparisons with NaN are false, so NaN passes the check and no exception is thrown.

💥 **When it can happen.** The line is reached by two public paths: by the deserialization of data in which the stored maximum load factor is NaN, and by a direct call of the public function `max_load_factor(float)` with NaN. The library never writes NaN itself, but it does not reject it either. The value that the conversion gives is unpredictable, and `m_load_threshold` decides when the table grows.

🔨 **Possible fix.** Reject `NaN` before the clamp, for example with `std::isnan(ml)`, or write the range check so that `NaN` fails it (`!(ml >= MIN && ml <= MAX)`).

🧪 **Relation to our unit tests.** The tests `test_deserialize_invalid_min_load_factor` and `test_deserialize_invalid_max_load_factor` check values outside the allowed range. They do not check `NaN`, which is the case that the fuzzer found.

⚖️ **Assessment: true positive.** This is a real defect in the library, not a false positive of the sanitizer. The conversion of `NaN` to `unsigned long` is undefined behavior according to the C++ standard, and the code reaches it through public functions (`deserialize` and `max_load_factor`).

---

## ✅ 5. Conclusions

- 🟢 The fuzzer needs no hand-written test cases. Only the harness is written by hand, and the seed corpus makes the fuzzer reach the deeper code faster.
- 🔴 The fuzzer found undefined behavior in the first seconds of the run: `max_load_factor` accepts `NaN`, because `std::clamp` does not change it, and then converts it to `unsigned long` (`robin_hash.h:1070`).
- 🟡 The problem can be triggered with corrupted serialized data or with a direct call of `max_load_factor(NaN)`, and it matters wherever data from an untrusted source is deserialized.
- 🟡 The run stopped at the first problem, so other problems may exist behind it. They were not investigated.
