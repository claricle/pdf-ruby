# frozen_string_literal: true

require "spec_helper"
require "json"
require "json_schemer"
require "lens_core"

CORPUS_DIR = File.expand_path("../../fixtures/pdfs/corpus", __dir__)

RSpec.describe "Pinned corpus through Eikogram::Pdf::Lens" do
  let(:manifest) { JSON.parse(File.read(File.join(CORPUS_DIR, "manifest.json"))).fetch("entries") }
  let(:schema) { JSONSchemer.schema(JSON.parse(File.read(LensCore::Schema::PATH))) }

  def report_json(entry)
    report = Eikogram::Pdf::Lens.validate(File.binread(File.join(CORPUS_DIR, entry.fetch("file"))))
    JSON.parse(LensCore::Renderers::Json.render(report))
  end

  it "lists every corpus file in the manifest and vice versa" do
    on_disk = Dir.children(CORPUS_DIR).grep(/\.bin\z/).sort
    expect(manifest.map { |e| e.fetch("file") }.sort).to eq(on_disk)
  end

  it "has at least one valid and one hostile entry" do
    expect(manifest.map { |e| e.fetch("valid") }.uniq).to contain_exactly(true, false)
  end

  JSON.parse(File.read(File.join(CORPUS_DIR, "manifest.json"))).fetch("entries").each do |entry|
    describe entry.fetch("file") do
      it "validates without raising and matches its manifest entry" do
        json = nil
        expect { json = report_json(entry) }.not_to raise_error
        expect(schema.validate(json).to_a).to eq([])
        expect(json["schema_version"]).to eq(1) # lens-diagnostics-v1
        expect(json["valid"]).to eq(entry.fetch("valid"))
        expect(json["diagnostics"].map { |d| d["kind"] }.uniq.sort).to eq(entry.fetch("kinds").sort)
      end
    end
  end
end
