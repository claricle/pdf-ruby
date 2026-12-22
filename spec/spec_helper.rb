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
  def fixture_path(*segments)
    File.join(__dir__, "fixtures", *segments)
  end

  def read_fixture(*segments)
    File.binread(fixture_path(*segments))
  end
end

RSpec.configure { |c| c.include PdfSpecHelpers }
