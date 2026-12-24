# Project Overview
- **Goal:** The goal of this library is to provide general data structures as alternatives to the Zig standard library with more opt-in features and tunable parameters. It also provides bindings for a number of common and useful libraries for creating cross-platform applications and games.
- **Zig Version:** 0.17.0
- **Layout:**
  - `build/`: build scripts for optional modiules and sample apps
  - `samples/`: Sample applications
  - `src/_root.zig`: Top-level library exports.
  - `src/_fuzz.zig`: Main function entrypoint for library fuzz tests.
  - `src/_bench.zig`: Main function entrypoint for library bench tests.
  - `src/`: Core implementation modules.
  - `vendor/`: Locally vendored assets and libraries
  - `test_out/<module>/`: output locations for tests that create files
s
# Build & Verification Commands
- **Check compilation & types:** `./run_check.sh`
- **Run all unit tests:** `./run_tests.sh`

# Zig & Library Invariants
- **Identifier conventions** Type identifiers and methods that return types have PascalCase names. Function, variable, and field identifiers always use snake_case. constant and enum/union tag identifiers always use UPPER_SNAKE_CASE.
- **API stability:** The API is allowed to change/break. The library is in early development. If an API changes, do not create compatability aliases, go and change all callsites instead.
- **Error Handling vs Assertions:** Heavily favor using assertions (`src/Assert.zig`) for most API that can fail and is expected to be developer-facing. Only if a parameter/data source is end-user facing or accesses data of unkown provenance or correctness should errors be favored. Wrappers around C libraries that might error may also prefer returning errors.
- **Dependency Vendoring:** Never automatically pull in dependencies or vendor in libraries or assets. You may only use dependencies already defined by the `build.zig.zon` file or already in the `/vendor` directory. You may zig fetch the dependencies if they are not already fetched.
- **C Library wrapper modules** Detailed guidelines for writing ig wrpappers for C libraris is in `dev/C_Library_Wrapper_Guidelines.md`