# frozen_string_literal: true

module Eikogram
  module Pdf
    module Source
      # Classical xref section parser (s7.5.4). Reads the table starting
      # at the given byte offset and returns an +XrefSection+.
      #
      # Format:
      #   xref
      #   <start_oid> <count>
      #   <10-digit offset> <5-digit gen> <n|f>
      #   ...
      #   trailer
      module XrefTableReader
        ENTRY_RE = /\A(\d{1,10})\s+(\d{1,5})\s+([nf])\z/.freeze
        SUBHEADER_RE = /\A(\d+)\s+(\d+)\z/.freeze
        private_constant :ENTRY_RE
        private_constant :SUBHEADER_RE

        module_function

        def read(io, offset, strict: false)
          io.seek(offset, IO::SEEK_SET)
          line = io.gets&.strip
          unless line == "xref"
            raise Eikogram::Pdf::ParseError.new("missing xref keyword at #{offset}", source_position: offset)
          end

          section = XrefSection.new
          next_oid = 0
          loop do
            position = io.pos
            raw = io.gets
            break unless raw

            line = raw.strip
            next if line.empty?
            break if line == "trailer"

            if (m = SUBHEADER_RE.match(line))
              next_oid = m[1].to_i
              count = m[2].to_i
              read_entries(io, section, next_oid, count, strict: strict)
            elsif (m = ENTRY_RE.match(line))
              # Lone entry without a subheader (some PDFs do this).
              add_entry(section, next_oid, m, position)
              next_oid += 1
            else
              # Unknown line — stop or skip. Be tolerant and stop.
              break
            end
          end
          section
        end

        def read_entries(io, section, start_oid, count, strict:)
          count.times do |i|
            position = io.pos
            row = io.gets&.strip
            entry = ENTRY_RE.match(row)
            oid = start_oid + i
            if strict && !entry
              raise Eikogram::Pdf::ParseError.new("malformed xref entry for object #{oid}", source_position: position)
            end
            break unless row

            add_entry(section, oid, entry, position) if entry
          end
        end
        private_class_method :read_entries

        def add_entry(section, oid, m, position)
          offset_val = m[1].to_i
          gen = m[2].to_i
          flag = m[3]
          if flag == "n"
            section.add_in_use(oid, gen, offset_val, source_position: position)
          else
            section.add_free(oid, gen, offset_val)
          end
        end
        private_class_method :add_entry
      end
    end
  end
end
