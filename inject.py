import lief, sys

binary_path = sys.argv[1]
dylib_name  = sys.argv[2]
load_path   = "@executable_path/" + dylib_name

fat = lief.MachO.parse(binary_path)
if fat is None:
    print("lief could not parse binary", file=sys.stderr)
    sys.exit(1)

count = 0
for binary in fat:
    # lief 0.13: DylibCommand.weak_library(path)
    # lief 0.14+: DylibCommand(name, timestamp, current_version, compat_version)
    if hasattr(lief.MachO.DylibCommand, 'weak_library'):
        lib = lief.MachO.DylibCommand.weak_library(load_path)
    else:
        lib = lief.MachO.DylibCommand(load_path, 0, 0, 0)
    binary.add(lib)
    count += 1

fat.write(binary_path)
print("Injected", load_path, "into", count, "slice(s)")
