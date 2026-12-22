// A program that creates the starting inputs (the seed corpus) for the fuzzer.
//
// A fuzzer works much better when it starts from valid inputs, because it can
// reach the deeper parts of the code that reads the buckets. This program
// creates several valid serialized maps with the real serialization function of
// the library and writes them into files.
//
// Usage:
//   corpus_generator <output directory>

#include <cstddef>
#include <cstdint>
#include <fstream>
#include <iostream>
#include <string>

#include "fuzz_common.h"

namespace {

// A serializer for the library: instead of a file, it appends the bytes of every
// value to a string. It is the mirror image of the deserializer in the fuzzer.
struct bytes_serializer {
    std::string bytes;

    template <class T>
    void operator()(const T& value) {
        if constexpr(fuzz::is_pair<T>::value) {
            // An element of the map is a pair: write the key first, then the value.
            (*this)(value.first);
            (*this)(value.second);
        } else {
            bytes.append(reinterpret_cast<const char*>(&value), sizeof(T));
        }
    }
};

// Writes one file. The first byte is the mode of the fuzzer (0 or 1), and then
// the serialized map follows.
void write_file(const std::string& path, char mode, const std::string& bytes) {
    std::ofstream file(path, std::ios::binary);
    file.put(mode);
    file.write(bytes.data(), static_cast<std::streamsize>(bytes.size()));
}

}  // namespace

int main(int argc, char** argv) {
    if(argc < 2) {
        std::cerr << "Usage: " << argv[0] << " <output directory>\n";
        return 1;
    }
    const std::string directory = argv[1];

    // Maps of several sizes: empty, with one element, and with 10 and 100 elements.
    for(const int count : {0, 1, 10, 100}) {
        fuzz::Map map;
        for(int i = 0; i < count; i++) {
            map.emplace(i * 13, i);
        }
        
        // In the bigger maps, erase every third element, so that the table has empty
        // buckets between the filled ones.
        if(count >= 10) {
            for(int i = 0; i < count; i += 3) {
                map.erase(i * 13);
            }
        }

        bytes_serializer serializer;
        map.serialize(serializer);

        // Every map is written for both modes of the fuzzer.
        write_file(directory + "/seed_" + std::to_string(count) + "_mode0.bin", 0, serializer.bytes);
        write_file(directory + "/seed_" + std::to_string(count) + "_mode1.bin", 1, serializer.bytes);
    }

    return 0;
}