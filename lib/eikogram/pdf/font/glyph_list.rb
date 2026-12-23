# frozen_string_literal: true

module Eikogram
  module Pdf
    module Font
      # Adobe Glyph List — maps glyph names to Unicode codepoints.
      # Loaded from data/eikogram/pdf/glyphlist.txt.
      module GlyphList
        class << self
          # The Adobe Glyph List: { glyph name => Unicode string }.
          #
          # @return [Hash<String, String>] the frozen, shareable table
          def table
            TABLE
          end

          def [](glyph_name)
            TABLE[glyph_name]
          end

          def unicode_for(glyph_name)
            TABLE[glyph_name]
          end

          private

          def parse(text)
            text.each_line.with_object({}) do |line, h|
              next if line.start_with?("#")

              parts = line.strip.split(";")
              next unless parts.length >= 2

              name = parts[0]
              value = parts[1]
              # Glyphlist files come in two formats: Adobe's canonical
              # ("2013 2014" — hex codepoints space-separated) and
              # repackagings that use literal Unicode ("–"). Detect by
              # whether the value is all-hex.
              h[name] = if !value.empty? && value.match?(/\A[0-9A-Fa-f ]+\z/)
                          unicodes = value.split.map { |hex| hex.to_i(16) }
                          unicodes.map { |cp| [cp].pack("U") }.join
                        else
                          value
                        end
            end
          end
        end

        # GLOBAL READ-ONLY: parsed once when this file loads, deep-frozen and
        # shareable, so every Ractor reads the same table. Nothing ever
        # writes it — a later write is a bug.
        TABLE = begin
          path = File.join(Eikogram::Pdf::DataDir.root, "glyphlist.txt")
          raw = if File.exist?(path)
                  parse(File.read(path, encoding: "UTF-8"))
                else
                  {}
                end
          Ractor.make_shareable(raw)
        end
      end
    end
  end
end
