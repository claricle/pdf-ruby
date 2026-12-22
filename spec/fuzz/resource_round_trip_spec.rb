# frozen_string_literal: true

require "spec_helper"
require "timeout"
require_relative "../support/pdf_resource_inputs"

RSpec.describe "seeded PDF resource round trips" do
  let(:seed) { PdfResourceInputs.seed }

  iterations = Integer(ENV.fetch("EIKOGRAM_PDF_RESOURCE_ITERATIONS", "16"), 10)
  raise ArgumentError, "EIKOGRAM_PDF_RESOURCE_ITERATIONS must be positive" unless iterations.positive?

  it "generates the same inputs for the same seed (seed=#{PdfResourceInputs.seed})" do
    first = PdfResourceInputs.new(seed)
    second = PdfResourceInputs.new(seed)
    expect(Array.new(3) { first.next_case }).to eq(Array.new(3) { second.next_case })
  end

  it "enforces the document's FlateDecode limit when loading an indirect stream (seed=#{PdfResourceInputs.seed})" do
    input = PdfResourceInputs.new(seed).next_case
    limit = input.fetch(:content).bytesize - 1
    Timeout.timeout(5) do
      document = Eikogram::Pdf.parse(input.fetch(:bytes), config: { "filter.max_decoded_bytes" => limit })
      stream = document.object(Eikogram::Pdf::Model::Reference.new(input.fetch(:oid), 0))
      expect { stream.decoded_stream }.to raise_error(Eikogram::Pdf::FilterError, /decoded byte limit/) do |error|
        expect(error.filter_name).to eq("FlateDecode")
      end
    end
  end

  iterations.times do |index|
    it "preserves objects, decoded bytes and content operands (seed=#{PdfResourceInputs.seed} case=#{index})" do
      input = PdfResourceInputs.new(seed + index).next_case
      Timeout.timeout(5) do
        document = Eikogram::Pdf.parse(input.fetch(:bytes), config: {
          "source.recover_malformed" => false,
          "filter.max_decoded_bytes" => 1024,
        })
        document.each_indirect_object { |_object| nil }
        stream = document.object(Eikogram::Pdf::Model::Reference.new(input.fetch(:oid), 0))
        expect(stream.value[:Values]).to eq(input.fetch(:values))
        decoded = stream.decoded_stream
        expect(decoded).to eq(input.fetch(:content))
        invocations = Eikogram::Pdf::Content::Parser.parse(decoded).each_invocation.to_a
        expect(invocations.map { |operator, _operands| operator.name }).to eq(%w[q re f Q])
        expect(invocations.map(&:last)).to eq([[], input.fetch(:operands), [], []])
      end
    end
  end
end
