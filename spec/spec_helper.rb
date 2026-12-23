# frozen_string_literal: true

if ENV["COVERAGE"]
  require "simplecov"
  SimpleCov.start do
    add_filter "/spec/"
    add_filter "/pkg/"
    add_filter "/data/"
    add_group "Source", "lib/eikogram/pdf/source"
    add_group "Model", "lib/eikogram/pdf/model"
    add_group "Filters", "lib/eikogram/pdf/filter"
    add_group "Content", "lib/eikogram/pdf/content"
    add_group "Font", "lib/eikogram/pdf/font"
    add_group "Encryption", "lib/eikogram/pdf/encryption"
    add_group "Tasks", "lib/eikogram/pdf/task"
    add_group "CLI", "lib/eikogram/pdf/cli.rb"
    add_group "Document facade", "lib/eikogram/pdf/document"
    minimum_coverage 50
    minimum_coverage_by_file 10
  end
end

require "eikogram/pdf"

RSpec.configure do |config|
  config.example_status_persistence_file_path = ".rspec_status"
  config.disable_monkey_patching!
  config.expect_with :rspec do |c|
    c.syntax = :expect
  end
end

module PdfSpecHelpers
  # Ractor#value replaced Ractor#take in Ruby 4.0; CI runs 3.2 through 4.x.
  RACTOR_TAKE = RUBY_VERSION.split(".").first.to_i < 4

  def fixture_path(*segments)
    File.join(__dir__, "fixtures", *segments)
  end

  def read_fixture(*segments)
    File.binread(fixture_path(*segments))
  end

  # The result of a finished worker Ractor, on any supported Ruby.
  def ractor_result(worker)
    return worker.take if RACTOR_TAKE

    worker.value
  end

  # Spawn a worker Ractor, or skip the example on Windows: a GC triggered in a
  # worker Ractor hangs the process in rb_ractor_sched_barrier_start while the
  # main Ractor waits on its port (Ruby bug #21537, still open).
  def worker_ractor(*, &)
    skip "Ruby bug #21537: a GC inside a worker Ractor hangs on Windows" if Gem.win_platform?

    Ractor.new(*, &)
  end
end

RSpec.configure { |c| c.include PdfSpecHelpers }
