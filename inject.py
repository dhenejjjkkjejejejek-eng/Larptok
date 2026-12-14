import lief, sys, os

binary_path = sys.argv[1]
dylib_name  = sys.argv[2]

fat = lief.MachO.parse(binary_path)
if fat is None:
    print("lief could not parse binary", file=sys.stderr)
    sys.exit(1)

load_path = "@executable_path/" + dylib_name
for binary in fat:
    lib = lief.MachO.DylibCommand.weak_library(load_path)
    binary.add(lib)
fat.write(binary_path)
print("Injected", load_path, "into", sum(1 for _ in fat), "arch slice(s)")
