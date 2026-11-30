ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../Gemfile", __dir__)

require "bundler/setup" # Set up gems listed in the Gemfile.
# `bin/rails quality` measures coverage, which has to start before any app code
# loads. Configured in .simplecov.
require "simplecov" if ENV["COVERAGE"]
# Speed up boot time by caching expensive operations. Not under coverage: Ruby
# 3.4.13+ raises "should not compile with coverage" when Bootsnap caches compiled
# code while coverage runs, and coverage runs can't use that cache anyway.
require "bootsnap/setup" unless ENV["COVERAGE"]
