// A fuzz test (a harness for libFuzzer) for the deserialization of tsl::robin_map.
//
// libFuzzer calls the function LLVMFuzzerTestOneInput many times, every time with
// a different array of bytes. This harness interprets the bytes as a serialized
// map and gives them to the deserialization function of the library
// (deserialize_impl, the function that parses data from an external source).
// The program is compiled with the sanitizers (AddressSanitizer and
// UndefinedBehaviorSanitizer), so every memory error or undefined behavior is
// reported as a crash.

#include <cstddef>
#include <cstdint>
#include <cstring>
#include <exception>

#include "fuzz_common.h"

namespace {

// The exception that the deserializer throws when it has no more bytes to read.
struct out_of_data {};

// A deserializer for the library: instead of a file, it reads the values from the
// bytes that libFuzzer gave. The library calls operator()<T>() once for every
// field of the serialized map and expects a value of the type T.
struct bytes_deserializer {
    const std::uint8_t* data;
    std::size_t size;
    std::size_t pos;

    template <class T>
    T operator()() {
        if constexpr(fuzz::is_pair<T>::value) {
            // An element of the map is a pair: read the key first, then the value.
            typename T::first_type first = (*this).template operator()<typename T::first_type>();
            typename T::second_type second = (*this).template operator()<typename T::second_type>();
            return T(first, second);
        } else {
            // Any other value: copy sizeof(T) bytes. If there are not enough bytes,
            // the input is too short and the reading stops.
            if(size - pos < sizeof(T)) {
                throw out_of_data{};
            }
            T value{};
            std::memcpy(&value, data + pos, sizeof(T));
            pos += sizeof(T);
            return value;
        }
    }
};

// The layout of the beginning of a serialized map, as deserialize_impl reads it:
//   version (8 bytes), hash_stored (2 bytes), number of elements (8 bytes),
//   bucket count (8 bytes), minimum load factor (4 bytes), maximum load factor
//   (4 bytes), and then the buckets. The first byte of the input of the fuzzer
//   is not a part of the map. It chooses the mode of the deserialization.
constexpr std::size_t kNbElementsOffset = 1 + 8 + 2;
constexpr std::size_t kBucketCountOffset = kNbElementsOffset + 8;

// The data decides how many elements and buckets the map gets. A huge number
// would only make the program allocate a huge amount of memory, which is not
// interesting for the fuzzing, so such inputs are skipped.
constexpr std::uint64_t kMaxCount = 1 << 14;

bool within_limits(const std::uint8_t* data, std::size_t size) {
    if(size < kBucketCountOffset + sizeof(std::uint64_t)) {
        return true;  // Too short to hold the counts, the reading stops anyway.
    }
    std::uint64_t nb_elements = 0;
    std::uint64_t bucket_count = 0;
    std::memcpy(&nb_elements, data + kNbElementsOffset, sizeof(nb_elements));
    std::memcpy(&bucket_count, data + kBucketCountOffset, sizeof(bucket_count));
    return nb_elements <= kMaxCount && bucket_count <= kMaxCount;
}

// Uses the deserialized map in several ways, so that the sanitizers can detect a
// problem in a map that was built from corrupted data.
void exercise(fuzz::Map& map) {
    long long sum = 0;

    // Go through all the elements.
    for(const auto& element : map) {
        sum += static_cast<long long>(element.first) + element.second;
    }

    // Look up every key.
    for (const auto& element : map) {
        auto it = map.find(element.first);
        if(it != map.end()) {
            sum += it->second;
        }
    }

    // Insert, erase, and clear.
    map.emplace(1, 2);
    map.erase(1);
    map.clear();

    // The sum is written into a volatile variable, so that the compiler cannot
    // remove the loops above.
    static volatile long long sink;
    sink = sum;
}

}  // namespace

// The function that libFuzzer calls with every generated input.
extern "C" int LLVMFuzzerTestOneInput(const std::uint8_t* data, std::size_t size) {
    if(size == 0 || !within_limits(data, size)) {
        return 0;
    }

    // The first byte chooses the mode: hash_compatible is false (the elements are
    // inserted one by one) or true (the table is restored as it was saved).
    const bool hash_compatible = (data[0] & 1) != 0;

    // The rest of the bytes is the serialized map.
    bytes_deserializer deserializer{data + 1, size - 1, 0};

    try {
        fuzz::Map map = fuzz::Map::deserialize(deserializer, hash_compatible);
        exercise(map);
    } catch(const out_of_data&) {
        // The input is too short. That is expected.
    } catch(const std::exception&) {
        // The library rejected the data (for example std::runtime_error for an
        // invalid version) or it could not allocate the memory. That is expected.
    }

    return 0;
}