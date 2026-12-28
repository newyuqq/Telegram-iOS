load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library", "swift_test")

swift_library(
    name = "YuGramKit",
    module_name = "YuGramKit",
    srcs = glob(["Sources/*.swift"]),
    visibility = ["//visibility:public"],
)

swift_test(
    name = "LocalCollectionTests",
    srcs = [
        "Sources/LocalCollection.swift",
        "Tests/LocalCollectionTests.swift",
    ],
)
