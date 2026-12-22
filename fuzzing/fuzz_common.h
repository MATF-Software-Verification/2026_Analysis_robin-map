// Definitions that are shared by the fuzzer (fuzz_deserialize.cpp) and by the
// generator of the starting inputs (corpus_generator.cpp). Both programs have to
// use exactly the same type of the map and the same format of the bytes.

#ifndef FUZZ_COMMON_H
#define FUZZ_COMMON_H

#include <cstdint>
#include <functional>
#include <memory>
#include <type_traits>
#include <utility>

#include <tsl/robin_map.h>

namespace fuzz {

// The map that is fuzzed: the keys and the values are 32-bit integers, and the
// last template argument (true) makes the map store the hash of every key
// (StoreHash). In this way the fuzzer reaches also the code that reads and
// writes the stored hashes.
using Map = tsl::robin_map<std::int32_t, std::int32_t, std::hash<std::int32_t>,
                           std::equal_to<std::int32_t>,
                           std::allocator<std::pair<std::int32_t, std::int32_t>>, true>;

// A helper that tells whether the type T is std::pair. An element of the map is
// a pair (key, value), and it is written and read as two separate integers.
template <class T>
struct is_pair : std::false_type {};

template <class A, class B>
struct is_pair<std::pair<A, B>> : std::true_type {};

}  // namespace fuzz

#endif  // FUZZ_COMMON_H