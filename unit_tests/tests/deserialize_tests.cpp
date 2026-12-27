// Tells the Boost.Test header to use the dynamically linked Boost Unit Test
// Framework, and to generate the entry point (main) for this test module itself.
#define BOOST_TEST_DYN_LINK

// Defines the name of the Boost.Test module. It must appear in only one .cpp
// file that is linked into the test executable, to avoid duplicated symbols.
#define BOOST_TEST_MODULE CustomRobinHashTests

// The main header of the Boost.Test framework (BOOST_AUTO_TEST_SUITE,
// BOOST_AUTO_TEST_CASE, BOOST_CHECK_THROW, BOOST_REQUIRE_LT, BOOST_REQUIRE_EQUAL).
#include <boost/test/unit_test.hpp>

#include <vector>          
#include <string>          
#include <cstdint>         
#include <cstring> // std::memcpy for copying raw bytes
#include <stdexcept>   
    
#include <tsl/robin_map.h> // The main header of tsl::robin_map (it includes robin_hash.h too)

namespace {

// A helper mock deserializer that simulates a stream of serialized data.
// Instead of reading from a file or a string, it returns prepared blocks of bytes
// (chunks), in the order in which deserialize_impl asks for them through
// deserialize_value<T>(ds).
struct scripted_deserializer {
    std::vector<std::string> chunks;  // The raw representations of the individual fields
    std::size_t idx = 0;              // The index of the next block to read

    template <typename T>
    T operator()() {
        // Check that there are still prepared blocks before reading.
        BOOST_REQUIRE_LT(idx, chunks.size());

        // Make sure that the size of the prepared block is exactly the size of the
        // expected type T (this avoids reading out of range or misinterpreting bytes).
        BOOST_REQUIRE_EQUAL(chunks[idx].size(), sizeof(T));

        T val{};
        std::memcpy(&val, chunks[idx].data(), sizeof(T));
        ++idx;
        return val;
    }
};

// Converts any trivially copyable value v into a string of exactly sizeof(T)
// bytes that holds the bytes of the value in memory.
template <typename T>
std::string to_bytes(const T& v) {
    std::string s(sizeof(T), '\0');
    std::memcpy(s.data(), &v, sizeof(T));
    return s;
}

}  // namespace

// A group of tests for invalid or mismatched input data during deserialization.
BOOST_AUTO_TEST_SUITE(test_deserialize_invalid_input)

// Test 1: an invalid version of the serialization protocol (covers the branch at line 1453).
BOOST_AUTO_TEST_CASE(test_deserialize_invalid_version) {
    using Map = tsl::robin_map<int, int>;
    using slz_size_type = std::uint64_t;

    scripted_deserializer ds;
    // We deliberately pass a value that is different from the supported version of
    // the protocol (SERIALIZATION_PROTOCOL_VERSION).
    const slz_size_type bad_version = 999999;
    ds.chunks.push_back(to_bytes(bad_version));

    Map map;
    // deserialize_impl reads the version first and immediately throws
    // std::runtime_error if it is not supported.
    BOOST_CHECK_THROW(map.deserialize(ds, true), std::runtime_error);
}

// Test 2: min_load_factor is outside of the allowed range (covers the branch at line 1477).
BOOST_AUTO_TEST_CASE(test_deserialize_invalid_min_load_factor) {
    using Map = tsl::robin_map<int, int>;
    using slz_size_type = std::uint64_t;

    scripted_deserializer ds;
    const slz_size_type version = 1;
    // For tsl::robin_map<int, int> the default StoreHash is false, so hash_stored has
    // to be 0 when hash_compatible = true, so that the test does not fail earlier on the StoreHash check.
    const std::int16_t hash_stored = 0;
    const slz_size_type nb_elements = 0;
    const slz_size_type bucket_count = 0;

    // The negative value (-0.5f) is below MINIMUM_MIN_LOAD_FACTOR (0.0f), which triggers the error.
    const float bad_min_lf = -0.5f;
    const float valid_max_lf = 0.5f;

    // The order of the fields has to follow exactly the order of reading in deserialize_impl.
    ds.chunks = {
        to_bytes(version),
        to_bytes(hash_stored),
        to_bytes(nb_elements),
        to_bytes(bucket_count),
        to_bytes(bad_min_lf),
        to_bytes(valid_max_lf),
    };

    Map map;
    BOOST_CHECK_THROW(map.deserialize(ds, true), std::runtime_error);
}

// Test 3: max_load_factor is outside of the allowed range (covers the branch at line 1486).
BOOST_AUTO_TEST_CASE(test_deserialize_invalid_max_load_factor) {
    using Map = tsl::robin_map<int, int>;
    using slz_size_type = std::uint64_t;

    scripted_deserializer ds;
    const slz_size_type version = 1;
    const std::int16_t hash_stored = 0;  // Consistent with StoreHash = false
    const slz_size_type nb_elements = 0;
    const slz_size_type bucket_count = 0;

    const float valid_min_lf = 0.0f;
    // The value 5.0f is above MAXIMUM_MAX_LOAD_FACTOR (0.95f), so deserialize_impl
    // throws an error.
    const float bad_max_lf = 5.0f;

    ds.chunks = {
        to_bytes(version),
        to_bytes(hash_stored),
        to_bytes(nb_elements),
        to_bytes(bucket_count),
        to_bytes(valid_min_lf),
        to_bytes(bad_max_lf),
    };

    Map map;
    BOOST_CHECK_THROW(map.deserialize(ds, true), std::runtime_error);
}

// Test 4: the bucket count does not match the GrowthPolicy with hash_compatible = true (line 1529).
BOOST_AUTO_TEST_CASE(test_deserialize_growth_policy_bucket_mismatch) {
    // For tsl::robin_map<int, int> the default growth policy is
    // tsl::rh::power_of_two_growth_policy<2> (the number of buckets is a power of two).
    using Map = tsl::robin_map<int, int>;
    using slz_size_type = std::uint64_t;

    scripted_deserializer ds;
    const slz_size_type version = 1;
    const std::int16_t hash_stored = 0;
    const slz_size_type nb_elements = 0;

    // bucket_count_ds = 3 is not a power of two: GrowthPolicy(3) sets m_bucket_count
    // to 4, so the check m_bucket_count != bucket_count_ds (4 != 3) becomes true and
    // std::runtime_error is thrown.
    const slz_size_type bucket_count_ds = 3;
    const float min_lf = 0.0f;
    const float max_lf = 0.5f;

    ds.chunks = {
        to_bytes(version),
        to_bytes(hash_stored),
        to_bytes(nb_elements),
        to_bytes(bucket_count_ds),
        to_bytes(min_lf),
        to_bytes(max_lf),
    };

    Map map;
    BOOST_CHECK_THROW(map.deserialize(ds, true), std::runtime_error);
}

BOOST_AUTO_TEST_SUITE_END()