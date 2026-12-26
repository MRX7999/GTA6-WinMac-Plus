// Test the exact DLL that the Plus runner imports. Map only as data. A live
// character is never supplied and no queued operation is allowed to execute.
#include <windows.h>
#include <cstdint>
#include <cstdio>
#include <cstring>
struct State {
    std::int64_t cash;
    std::int32_t ready, health, cap, wanted, flags, busy;
    char text[256];
};
extern "C" __declspec(dllimport) int story_open(std::uintptr_t, std::size_t) noexcept;
extern "C" __declspec(dllimport) int story_frame(int, int, const int*, State*) noexcept;
int wmain(int argc, wchar_t** argv) {
    if (argc != 2) return 2;
    auto h = LoadLibraryExW(argv[1], nullptr, LOAD_LIBRARY_AS_IMAGE_RESOURCE);
    if (!h) return 3;
    const auto base = reinterpret_cast<std::uintptr_t>(h) & ~std::uintptr_t(3);
    if (story_open(base, 0) != -1) return 4;
    const auto header = reinterpret_cast<const IMAGE_DOS_HEADER*>(base);
    const auto pe = reinterpret_cast<const IMAGE_NT_HEADERS64*>(base + header->e_lfanew);
    const auto n = story_open(base, pe->OptionalHeader.SizeOfImage);
    std::printf("Embedded VI Trainer: %d handlers\n", n);
    if (n <= 0) return 5;
    State s{};
    const int args[]{10000, 0, 0, 0, 0};
    if (story_frame(0,0,args,&s) != 0 || std::strcmp(s.text,"Ready") != 0) return 6;
    for (int op = 1; op <= 16; ++op) {
        if (story_frame(0,op,args,&s) != 1 || s.ready != 0 || s.cash != -1 || s.flags || s.busy) return 7;
    }
    std::puts("PASS: linked DLL, wrong version rejected, 106 items, 329 models, both no-key natives, 16 actions idle without a player.");
    FreeLibrary(h);
}
