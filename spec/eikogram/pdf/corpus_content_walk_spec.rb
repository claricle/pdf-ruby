# frozen_string_literal: true

require "spec_helper"
require "json"
require "timeout"

CONTENT_WALK_CORPUS_DIR = File.expand_path("../../fixtures/pdfs/corpus", __dir__)

RSpec.describe "Pinned corpus through Eikogram::Pdf::Content::Processor" do
  manifest = JSON.parse(File.read(File.join(CONTENT_WALK_CORPUS_DIR, "manifest.json")))

  def walk_page(document, page, warnings)
    processor = Eikogram::Pdf::Content::Processor.new(
      config: document.config, resources: page.resources, document: document
    )
    processor.process(page.decoded_content)
    "ok"
  rescue Eikogram::Pdf::FormRecursionError => e
    expect(e.message).to include("invokes itself")
    e.class.name
  rescue Eikogram::Pdf::Error => e
    e.class.name
  ensure
    processor&.warnings&.each { |warning| warnings << warning.class.name }
  end

  def walk_file(path)
    document = Eikogram::Pdf.parse(File.binread(path), config: { "source.recover_malformed" => false })
    warnings = []
    pages = document.pages.map { |page| walk_page(document, page, warnings) }
    { "pages" => pages, "warnings" => warnings.uniq.sort }
  rescue Eikogram::Pdf::Error => e
    { (document ? "page_tree_error" : "parse_error") => e.class.name }
  end

  manifest.fetch("entries").each do |entry|
    it "matches the content walk for #{entry.fetch('file')}" do
      path = File.join(CONTENT_WALK_CORPUS_DIR, entry.fetch("file"))
      result = Timeout.timeout(2) { walk_file(path) }
      expect(result).to eq(entry.fetch("content_walk"))
    end
  end
end
