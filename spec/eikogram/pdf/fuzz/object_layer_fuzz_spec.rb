# frozen_string_literal: true

require "spec_helper"
require_relative "../../../support/fuzz_helpers"

RSpec.describe "seeded object-layer fuzzing" do
  let(:sources) { [FuzzHelpers.pdf_bytes(1), FuzzHelpers.pdf_bytes(3)] }

  before do
    # Warm lazy reader classes before measuring the heap of individual cases.
    sources.each { |bytes| FuzzHelpers.read_objects(bytes) }
  end

  FuzzHelpers::ITERATIONS.times do |iteration|
    mutation = FuzzHelpers::MUTATIONS[iteration % FuzzHelpers::MUTATIONS.length]
    label = "EIKOGRAM_PDF_FUZZ_SEED=#{FuzzHelpers.seed} iteration=#{iteration} mutation=#{mutation}"

    it "returns a document or typed error within resource bounds (#{label})" do
      random = Random.new(FuzzHelpers.seed + iteration)
      mutation = FuzzHelpers::MUTATIONS[iteration % FuzzHelpers::MUTATIONS.length]
      bytes = FuzzHelpers.mutate(sources.sample(random: random), mutation, random)
      before_bytes = FuzzHelpers.heap_bytes
      outcome = Timeout.timeout(FuzzHelpers::CASE_TIMEOUT) { FuzzHelpers.read_objects(bytes) }
      growth = FuzzHelpers.heap_bytes - before_bytes

      expect(outcome).to be_a(Eikogram::Pdf::Document).or be_a(Eikogram::Pdf::Error)
      # Includes the retained result; this bounds Ruby heap bytes, not process RSS.
      expect(growth).to be <= FuzzHelpers::MAX_HEAP_GROWTH
    end
  end
end
