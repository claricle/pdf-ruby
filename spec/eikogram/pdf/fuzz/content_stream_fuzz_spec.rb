# frozen_string_literal: true

require "spec_helper"
require_relative "../../../support/fuzz_helpers"

RSpec.describe "seeded content-stream fuzzing" do
  before do
    # Warm lazy classes before measuring the heap of individual cases.
    FuzzHelpers::CONTENT_SEED_STREAMS.each { |bytes| FuzzHelpers.process_content(bytes) }
  end

  FuzzHelpers::ITERATIONS.times do |iteration|
    mutation = FuzzHelpers::CONTENT_MUTATIONS[iteration % FuzzHelpers::CONTENT_MUTATIONS.length]
    label = "EIKOGRAM_PDF_FUZZ_SEED=#{FuzzHelpers.seed} iteration=#{iteration} mutation=#{mutation}"

    it "returns the processor or a typed error within resource bounds (#{label})" do
      random = Random.new(FuzzHelpers.seed + iteration)
      mutation = FuzzHelpers::CONTENT_MUTATIONS[iteration % FuzzHelpers::CONTENT_MUTATIONS.length]
      bytes = FuzzHelpers.mutate_content(FuzzHelpers.content_stream_bytes(random), mutation, random)
      before_bytes = FuzzHelpers.heap_bytes
      outcome = Timeout.timeout(FuzzHelpers::CASE_TIMEOUT) { FuzzHelpers.process_content(bytes) }
      growth = FuzzHelpers.heap_bytes - before_bytes

      expect(outcome).to be_a(Eikogram::Pdf::Content::Processor).or be_a(Eikogram::Pdf::Error)
      expect(growth).to be <= FuzzHelpers::MAX_HEAP_GROWTH
    end
  end
end
