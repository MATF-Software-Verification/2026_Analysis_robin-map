# 🦎 Lizard Analysis

🎯 **Goal:** to measure the structural complexity of the robin-map library and to identify functions that are hard to understand, test, and maintain.

Lizard does not look for bugs directly. High complexity is an indicator of risk: the more execution paths a function has, the more tests it needs and the more likely it is to hide a defect.

---

## 📦 1. Dependencies

- Python 3 with the `venv` module

```bash
sudo apt install python3-venv
```

- Lizard and its Python dependencies are listed in `requirements.txt`. The script installs them automatically into a virtual environment in `.venv/`. To install them manually:

```bash
python3 -m venv .venv
.venv/bin/python -m pip install -r lizard/requirements.txt
```
---

## ▶️ 2. Reproduction

From the repository root run:

```bash
chmod +x lizard/run_lizard.sh
./lizard/run_lizard.sh
```

> 💡 If you get a jinja2 warning, activate it with:

```bash
source .venv/bin/activate
pip install jinja2
deactivate
./lizard/run_lizard.sh
```

The script runs Lizard on `robin-map/include`, writes the results into `lizard/results/`, and opens the HTML report in the browser.

| File | Content |
| --- | --- |
| `lizard_full.txt` | Full text report: all functions with their metrics, per-file totals, and warnings |
| `lizard_warnings.txt` | Only the functions that exceed at least one threshold |
| `lizard_functions.csv` | Metrics of all functions in CSV format |
| `lizard_report.html` | Sortable and searchable HTML report |

The thresholds are set at the top of the script (see section 3).

---

## ⚙️ 3. Configuration

| Parameter | Option | Value | Reason |
| --- | --- | --- | --- |
| Language | <code>&#8209;l&nbsp;cpp</code> | C/C++ | The library is written in C++ |
| CCN threshold | `-C` | 10 | A commonly used limit for functions that are still easy to understand and test. It is stricter than Lizard's default of 15 |
| Length threshold | `-L` | 100 | Functions longer than about 100 lines are hard to read at once |
| Parameter threshold | `-a` | 5 | More than five parameters usually signals that a function does too much or that its arguments should be grouped |

A function is reported as a warning if it exceeds **any** of the three thresholds. These values are conventions, not rules, and were chosen to be stricter than Lizard's defaults so that more candidates are surfaced and can be reviewed manually.

---

## 📊 4. Results

This section presents the results of running Lizard, with the thresholds from section 3, on the four header files of the library. Section 4.1 gives the overall numbers, section 4.2 lists the functions that exceed a threshold, section 4.3 lists the next most complex functions, and section 4.4 reviews the most important findings manually.

### 📋 4.1 Summary

| Measure | Value |
| --- | --- |
| Analyzed files | 4 |
| Total NLOC | 2101 |
| Number of functions | 338 |
| Average NLOC per function | 4.5 |
| Average CCN | 1.4 |
| Average tokens per function | 34.0 |
| Warnings | 4 (about 1.2% of all functions) |

Per-file overview:

| File | NLOC | Avg. NLOC | Avg. CCN | Avg. tokens | Functions |
| --- | --- | --- | --- | --- | --- |
| `robin_growth_policy.h` | 219 | 5.9 | 1.8 | 35.1 | 18 |
| `robin_map.h` | 430 | 2.7 | 1.0 | 24.3 | 111 |
| `robin_hash.h` | 1145 | 7.4 | 1.9 | 50.5 | 124 |
| `robin_set.h` | 307 | 2.5 | 1.0 | 22.5 | 85 |

### 🚨 4.2 Functions exceeding the thresholds

| # | Function | Location | NLOC | CCN | Parameters | Length | Exceeded threshold |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | `robin_hash::deserialize_impl` | `robin_hash.h:1445` | 95 | **19** | 2 | **116** | CCN, length |
| 2 | `robin_hash::robin_hash` | `robin_hash.h:530` | 25 | 3 | **6** | 27 | parameters |
| 3 | `robin_map::robin_map` | `robin_map.h:165` | 7 | 1 | **6** | 7 | parameters |
| 4 | `robin_set::robin_set` | `robin_set.h:142` | 7 | 1 | **6** | 7 | parameters |

> ⚠️ Only one function (`deserialize_impl`) exceeds the complexity and length thresholds. The other three warnings are constructors flagged only because of their parameter count.

### 👀 4.3 Other notable functions

The following functions did not exceed any threshold, but have the highest CCN among those seen in the HTML report below `deserialize_impl`:

| Function | NLOC | CCN | Parameters |
| --- | --- | --- | --- |
| `robin_hash::insert_impl_with_hash` | 36 | 8 | 3 |
| `robin_hash::erase` | 49 | 7 | 2 |
| `robin_hash::rehash_on_extreme_load` | 18 | 7 | 1 |
| `robin_hash::numeric_cast` | 15 | 7 | 2 |

### 🔍 4.4 Manual review

#### 1) `robin_hash::deserialize_impl` (`robin_hash.h:1445`)

**🧩 What it does.** The function restores a hash table from a serialized stream. It reads, in order: the protocol version, whether a hash is stored per bucket, the number of elements, the bucket count, and the minimum and maximum load factor. After that it reads the content of every bucket (distance from the ideal bucket, optionally the truncated hash, and the value). It has two modes:

- `hash_compatible == false`: the table is only reserved and every element is re-inserted with `insert`. This is slower but works even if the hash function or the growth policy changed.
- `hash_compatible == true`: the bucket layout is restored directly as it was saved, without re-inserting. This is faster but valid only if the hash function and the growth policy are the same as during serialization.

**🔢 Why CCN is 19.** Counting the decision points in the source gives 18 decisions plus 1 for the base path:

| Part of the function | Decisions |
| --- | --- |
| Protocol version check (`if`) | 1 |
| Ternary operator when reading `hash_stored_for_bucket` | 1 |
| `StoreHash` compatibility check (`if` and `&&`) | 2 |
| `min_load_factor` range check (`if` and `\|\|`) | 2 |
| `max_load_factor` range check (`if` and `\|\|`) | 2 |
| Empty table check (`if(bucket_count_ds == 0)`) | 1 |
| Mode selection (`if (!hash_compatible)`) | 1 |
| Non-compatible mode: `for` loop, empty-bucket `if`, stored-hash `if` | 3 |
| Compatible mode: growth policy bucket count check (`if`) | 1 |
| Compatible mode: `for` loop, empty-bucket `if`, stored-hash `if` | 3 |
| Final check `if (!m_buckets_data.empty())` | 1 |
| **Total** | **18** |

Macros such as `tsl_rh_assert` and `TSL_RH_THROW_OR_TERMINATE` are not expanded by Lizard and do not add to the count.

**🔎 Causes of the complexity.**

1. The input comes from an external source, so almost every value is validated (version, `StoreHash`, both load factors, bucket count consistency), and every check is a branch that throws.
2. Two almost independent algorithms (the two modes) live in one function.
3. The loop that reads a bucket (distance, optional hash, value) is repeated in both modes.
4. Compound conditions with `&&` and `||` are counted as additional branches.

**⚖️ Assessment.** A large part of the complexity is justified by the amount of input validation, but the function has several responsibilities. It is the only real refactoring candidate in the library. A possible refactoring is to (a) move reading and validating the header into a separate function, (b) split the two modes into two functions. This could bring each resulting function to a CCN of roughly 5-8.

**🧪 Testing implications.** With CCN 19, covering every branch requires at least 19 test paths. The validation branches that throw (invalid version, invalid load factors, incompatible `StoreHash`, different growth policy) are only reached with corrupted or mismatched input, so they are easily missed by ordinary tests. This function is a good target for dedicated unit tests and for fuzzing, because it parses data from an external source.

#### 2) Constructors with 6 parameters (`robin_hash`, `robin_map`, `robin_set`)

These three warnings are technically correct but not real defects. The constructors have a very low CCN (1 for `robin_map` and `robin_set`, 3 for `robin_hash`), so they contain almost no logic. The large number of parameters comes from the library's goal of being a drop-in replacement for `std::unordered_map` and `std::unordered_set`, whose constructors take many optional arguments (such as the bucket count, hash function, key equality predicate, and allocator).

---

## ✅ 5. Conclusions

- 🟢 The library is structurally simple: the average CCN is 1.4 and the average function has 4.5 lines of code. Only 4 of 338 functions (about 1.2%) exceed any threshold.
- 🔴 `robin_hash::deserialize_impl` is the only function with a high complexity (CCN 19, 116 lines). The complexity comes mainly from validating external input and from handling two deserialization modes in one function. It is a candidate for refactoring and deserves dedicated tests.
- 🟡 The three constructor warnings (6 parameters each) were reviewed and judged to be a consequence of the standard-library-compatible interface, not a design defect.
