# 📊 Valgrind Massif Analysis
 
🎯 **Goal:** to measure how much heap memory `tsl::robin_map` uses, in comparison with `std::unordered_map`, when both maps hold the same elements, and to explain the difference.
 
Massif is a tool of the Valgrind suite that measures the heap memory of a program over time. It takes snapshots of the heap during the execution, and it shows which places in the code allocated the memory. It does not look for bugs, but it shows how a data structure uses memory. This is important for robin-map, because its main goals are speed and a compact layout of the data in memory.
 
---
 
## 📦 1. Dependencies
 
- Valgrind (with `ms_print`) and `g++`
 
```bash
sudo apt install build-essential valgrind
```
 
---
 
## ▶️ 2. Reproduction
 
From the repository root run:
 
```bash
chmod +x valgrind/massif/run_massif.sh
./valgrind/massif/run_massif.sh
```
 
The script builds the benchmark program [`massif_benchmark.cpp`](massif_benchmark.cpp), runs it under Massif once for each map, and prints the peak heap usage of both maps. The results are written into `valgrind/massif/results/`:
 
| File | Content |
| --- | --- |
| `peak_memory.txt` | The peak heap usage of both maps |
| `massif_robin_map.txt` | Readable Massif report for `tsl::robin_map` (graph of the memory over time and the places that allocate memory) |
| `massif_unordered_map.txt` | The same report for `std::unordered_map` |
| `massif.out.robin_map`, `massif.out.unordered_map` | Raw measurements of Massif |
 
---
 
## ⚙️ 3. Configuration
 
### ⏳ The workload
 
The benchmark program does the same work for both maps (the maps store pairs of two 64-bit integers, 16 bytes per element):
 
1. **Insertion:** 1,000,000 elements with pseudo-random keys are inserted. The map grows and rehashes several times.
2. **Erasure:** the first 500,000 inserted elements are erased.
3. **Destruction:** the map is destroyed and its memory is freed.
 
The keys come from a random number generator with a fixed seed, so both maps get exactly the same keys and every run gives the same result. The keys are not stored in a separate array, because such an array would be a part of the heap and would change the measurement.
 
For the measurement, the script adds the following options:

| Option | Meaning |
| --- | --- |
| `g++ -O2 -g` | The benchmark is optimized like a real program, and has debug information, so that Massif can show where memory is allocated. The internal assertions of the library are off, because `TSL_DEBUG` is not defined |
| <code>&#8209;&#8209;tool=massif</code> | Measure the usage of the heap memory |
| `--time-unit=B` | The time axis is the number of allocated and freed bytes (instead of the number of executed instructions). The result is the same on every run |
 
---
 
## 📊 4. Results

This section presents the results of running Massif on `massif_benchmark.cpp`. Section 4.1 compares peak heap usage across both containers, section 4.2 explains why `tsl::robin_map` reach memory peak, section 4.3 breaks down steady-state memory per element, and section 4.4 examines how heap usage behaves after erasing elements and destroying the maps.

### 📋 4.1 Peak heap usage
 
Massif reports for every snapshot the memory that the program requested (`useful-heap`) and the extra memory that the allocator needs for its own bookkeeping (`extra-heap`). The sum is the `total`.
 
| Map | Peak total | Requested by the program | Extra (allocator) |
| --- | --- | --- | --- |
| `tsl::robin_map` | 72.1 MiB | 72.07 MiB | 0.008 MiB (8,088 B) |
| `std::unordered_map` | 49.3 MiB | 34.0 MiB | 15.3 MiB (16,002,296 B) |
 
> 💡 For 1,000,000 elements of 16 bytes, the peak of `tsl::robin_map` is about 46% higher than the peak of `std::unordered_map`. The two maps differ in what the memory is spent on: `tsl::robin_map` requests about twice as much memory, but `std::unordered_map` loses almost a third of its total (15.3 MiB) to the bookkeeping of the allocator.
 
### 🔍 4.2 Why `tsl::robin_map` needs 72.1 MiB
 
`tsl::robin_map` keeps all its elements in one contiguous array of buckets (an `std::vector`). The array grows by the factor 2 (the growth policy `power_of_two_growth_policy<2>`), and the table grows when more than half of the buckets are used (the default maximum load factor is 0.5).
 
- A table with 2^20 buckets holds at most 524,288 elements. When the 524,289th element is inserted, the table grows to 2^21 buckets (2,097,152), which is enough for the 1,000,000 elements, because 1,000,000 is smaller than half of 2^21.
- While the table grows, the old array and the new array exist at the same time. This is the peak. The detailed snapshot of the peak (snapshot 59) shows that 75,497,472 bytes (99.89% of the heap) were allocated by one place in the code: the vector that is created in the constructor of `robin_hash`, which is called from `rehash_impl` (`robin_hash.h:1315`), which is called from `rehash_on_extreme_load` during `emplace`. 
- After the old array is freed, the program uses 2^21 · 24 bytes = 48 MiB. The snapshot right after the peak (snapshot 60) has 50,409,424 bytes, which is 48.07 MiB, and this is the plateau on the graph. The difference to 48 MiB is the constant allocation of 73,728 bytes (72 KiB) at the start of the program.
- The graph of the memory over time has only a few big steps. The memory of the map does not grow with every inserted element, but only when the whole array is replaced by a bigger one.
 
So the peak of `tsl::robin_map` is a **temporary peak during rehashing**, and it appears when the table has 524,288 elements, not at the end of the insertion.

### 📏 4.3 Memory per element
 
After the last rehashing, `tsl::robin_map` uses 48 MiB for 1,000,000 elements, which is about 50 bytes per element (the table is filled to 48%). `std::unordered_map` uses 49.3 MiB at the end of the insertion, which is about 52 bytes per element (24 B for the node, about 12 B for the array of buckets, and 16 B of the allocator). So without the temporary peak, the two maps use about the same amount of memory in this workload.
 
### 📉 4.4 The memory after the erasure
 
**`tsl::robin_map`:** the last snapshots show 50,409,424 bytes (48.07 MiB) in snapshots 60 and 61, and then a drop in one step to 77,840 bytes in snapshot 62 (only the constant allocation of the program remains), and to 0 in the last snapshot. During the erasure of the 500,000 elements nothing is allocated or freed, so the time axis does not advance, and the plateau on the graph covers both the end of the insertion and the erasure. The memory of the map is **not** reduced by the erasure. The erase functions have to return the next iterator, which a shrinking of the table would invalidate, so the table shrinks only on a later insertion, and only if the minimum load factor (0 by default) is exceeded. The whole array of 48 MiB is freed only when the map is destroyed.
 
---
 
## ✅ 5. Conclusions
 
- 🟡 For 1,000,000 pairs of two 64-bit integers, `tsl::robin_map` has a higher peak heap usage (72.1 MiB) than `std::unordered_map` (49.3 MiB).
- 🟢 The peak of `tsl::robin_map` is temporary. It appears during the last rehashing, when the old array (24 MiB) and the new array (48 MiB) exist at the same time. After the rehashing, the map uses 48 MiB, about the same as `std::unordered_map` (about 50 bytes per element in both maps).
- 🟢 `std::unordered_map` spends almost a third of its memory (15.3 MiB) on the bookkeeping of the allocator, because it makes one allocation for every element. `tsl::robin_map` stores the elements in one array, so it has practically no such overhead.
- 🟡 The result depends on the number of elements. The memory of `tsl::robin_map` grows in steps (the size of the table is a power of two), so for another number of elements the ratio between the two maps is different. [TODO: optional: repeat the measurement with a different number of elements by changing the variable `N` in `run_massif.sh`.]
- 🟡 After the erasure of half of the elements, `tsl::robin_map` keeps all its memory (48 MiB) until the map is destroyed, because its table does not shrink on erase. `std::unordered_map` frees the memory of the erased nodes immediately. [TODO: confirm for `std::unordered_map` after section 4.5 is completed.]
