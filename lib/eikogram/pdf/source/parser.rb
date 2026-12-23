# frozen_string_literal: true

require "stringio"

module Eikogram
  module Pdf
    module Source
      # Recursive-descent parser. Consumes tokens from a +Tokenizer+
      # and produces Eikogram::Pdf::Model values.
      #
      # Recognised productions:
      #   value      := scalar | array | dict | stream_indirect
      #   scalar     := number | name | string | hex_string | boolean | null | ref
      #   ref        := integer integer 'R'
      #   array      := '[' value* ']'
      #   dict       := '<<' (name value)* '>>'
      #   obj_decl   := integer integer 'obj'
      #   stream_obj := obj_decl dict 'stream' <bytes> 'endstream' 'endobj'
      #
      # References are emitted as +Model::Reference+ values (deferred
      # resolution). The caller resolves them via the owning Document.
      class Parser
        attr_reader :tokenizer, :document

        # Uses the document configuration unless an explicit config is supplied.
        def initialize(tokenizer, document: nil, config: nil)
          @tokenizer = tokenizer
          @document = document
          @config = config || document&.config || Eikogram::Pdf::Configuration.new
          @nesting_depth = 0
        end

        def parse_value
          tok = tokenizer.next_token
          return nil if tok.nil?

          case tok.type
          when :integer, :real then maybe_reference(tok) || tok.value
          when :name then Eikogram::Pdf::Model::Cos::NameEncoding.decode(tok.value)
          when :string, :hex_string then tok.value
          when :true then true
          when :false then false
          when :null then nil
          when :array_open then parse_array_body
          when :dict_open then parse_dict_body
          else
            raise syntax_error("unexpected token #{tok.inspect}", tok)
          end
        end

        # Parse `<N> <G> obj <body> endobj` (with optional stream).
        # Returns a Model::Object subclass (Dictionary / Stream / etc.).
        # An optional block can reject the object by oid and generation
        # before parsing its body.
        def parse_indirect_object
          oid = expect_type(:integer).value
          gen = expect_type(:integer).value
          expect_keyword("obj")
          return nil if block_given? && !yield(oid, gen)

          value = parse_value
          tok = tokenizer.peek
          if tok&.type == :keyword && tok.value == "stream"
            tokenizer.next_token
            stream = read_stream_payload(value)
            expect_keyword("endstream")
            expect_keyword("endobj")
            wrap_stream(value, stream, oid: oid, gen: gen)
          else
            expect_keyword("endobj")
            wrap_object(value, oid: oid, gen: gen)
          end
        end

        def parse_dict
          tok = tokenizer.peek
          return nil if tok.nil?
          raise syntax_error("expected <<, got #{tok.inspect}", tok) unless tok.type == :dict_open

          tokenizer.next_token
          parse_dict_body
        end

        private

        def with_nesting_depth
          @nesting_depth += 1
          if @nesting_depth > @config["parser.max_nesting_depth"]
            raise Eikogram::Pdf::ParseError::NestingDepthExceeded.new("maximum parser nesting depth exceeded",
                                                                      source_position: tokenizer.io.pos)
          end

          yield
        ensure
          @nesting_depth -= 1
        end

        def parse_array_body
          with_nesting_depth do
            arr = []
            loop do
              tok = tokenizer.peek
              raise syntax_error("unterminated array") if tok.nil?

              break if tok.type == :array_close

              arr << parse_value
            end
            tokenizer.next_token # consume ]
            arr
          end
        end

        def parse_dict_body
          with_nesting_depth do
            hash = {}
            loop do
              tok = tokenizer.peek
              raise syntax_error("unterminated dict") if tok.nil?

              break if tok.type == :dict_close

              key_tok = tokenizer.next_token
              unless key_tok.type == :name
                raise syntax_error("dict key must be a name, got #{key_tok.inspect}", key_tok)
              end

              key = Eikogram::Pdf::Model::Cos::NameEncoding.decode(key_tok.value)
              hash[key] = parse_value
            end
            tokenizer.next_token # consume >>
            hash
          end
        end

        # Lookahead: if next two tokens are <int> <'R'>, this is a Reference.
        def maybe_reference(first_tok)
          n1 = tokenizer.peek(0)
          n2 = tokenizer.peek(1)
          return nil unless n1&.type == :integer
          return nil unless n2&.type == :keyword && n2.value == "R"

          tokenizer.next_token # consume n1
          tokenizer.next_token # consume R
          Eikogram::Pdf::Model::Reference.new(first_tok.value.to_i, n1.value.to_i)
        end

        def read_stream_payload(dict_value)
          skip_single_eol
          # Scan for endstream and use /Length to trim the trailing EOL
          # when it matches. Recovery ignores lengths beyond the source.
          scan_to_endstream(validated_stream_length(dict_value))
        end

        def validated_stream_length(dict_value)
          start = io.pos
          length = length_of(dict_value)
          return nil unless length.is_a?(Integer)

          io.seek(0, IO::SEEK_END)
          remaining = io.pos - start
          return length if length <= remaining
          return nil if @config["source.recover_malformed"]

          raise Eikogram::Pdf::SyntaxError::StreamLengthExceeded.new("declared stream length exceeds remaining source bytes",
                                                                     source_position: start)
        ensure
          io.seek(start, IO::SEEK_SET)
        end

        def endstream_next?
          cur = io.pos
          b = io.getbyte
          return false unless b

          io.ungetbyte(b)
          # Skip whitespace (max 2 bytes) then check for "endstream".
          skipped = 0
          while skipped < 2
            b = io.getbyte
            break unless b && Eikogram::Pdf::Source::Tokenizer::WHITESPACE_BYTES.include?(b)

            skipped += 1
          end
          io.ungetbyte(b) if b && !Eikogram::Pdf::Source::Tokenizer::WHITESPACE_BYTES.include?(b)
          peek_str = io.read(9)
          io.seek(cur, IO::SEEK_SET)
          peek_str == "endstream"
        end

        def scan_to_endstream(length = nil)
          start = io.pos
          chunk = io.read
          idx = chunk.index("endstream")
          if idx
            # Position IO at the start of "endstream" so the caller's
            # expect_keyword("endstream") can consume it normally.
            io.seek(start + idx, IO::SEEK_SET)
            content = chunk.byteslice(0, idx)
            strip_stream_eol(content, length)
          else
            io.seek(start, IO::SEEK_SET)
            +""
          end
        end

        # Stripping the EOL that precedes "endstream" (it is not part of
        # the stream data) is only unambiguous against the declared
        # /Length: when /Length is present and the bytes after it are
        # pure EOL, the payload is exactly /Length bytes. Without a
        # trustworthy /Length, strip exactly one EOL ("\r\n", "\n", or
        # "\r") — never more, or a payload whose final data byte looks
        # like an EOL loses a real byte (this corrupted AES ciphertext
        # whose last byte happened to be 0x0D).
        def strip_stream_eol(content, length)
          if length && content.bytesize >= length &&
              content.byteslice(length, 2).match?(/\A(\r\n|\n|\r)?\z/)
            return content.byteslice(0, length)
          end

          return content.sub(/\r\n\z/, "".b) if content.end_with?("\r\n")

          content.sub(/\n\z|\r\z/, "".b)
        end

        def length_of(dict_value)
          return nil unless dict_value.is_a?(::Hash)

          case dict_value[:Length]
          when Integer then dict_value[:Length]
          when Eikogram::Pdf::Model::Reference
            @document ? (@document.object(dict_value[:Length])&.value rescue nil) : nil
          end
        end

        def read_bytes(n)
          return +"".b if n.nil? || n.negative?

          bytes = io.read(n) || +"".b
          bytes.force_encoding(Encoding::BINARY)
        end

        def scan_to_endstream_length
          # No /Length — scan from current pos to next "endstream".
          # Returns the byte count up to (but not including) "endstream".
          start = io.pos
          chunk_size = 4096
          window = +""
          offset = 0
          loop do
            io.seek(start + offset, IO::SEEK_SET)
            piece = io.read(chunk_size)
            break unless piece

            window << piece
            idx = window.index("endstream")
            if idx
              io.seek(start + idx + "endstream".length, IO::SEEK_SET)
              return idx
            end
            offset += [piece.length - "endstream".length + 1, 1].max
          end
          io.seek(start, IO::SEEK_SET)
          0
        end

        def skip_single_eol
          b = io.getbyte
          return unless b

          if b == 13 # \r
            b2 = io.getbyte
            io.ungetbyte(b2) unless b2.nil? || b2 == 10
          elsif b != 10
            io.ungetbyte(b)
          end
        end

        def skip_whitespace
          loop do
            b = io.getbyte
            break if b.nil?

            if Eikogram::Pdf::Source::Tokenizer::WHITESPACE_BYTES.include?(b)
              next
            else
              io.ungetbyte(b)
              break
            end
          end
        rescue EOFError
          nil
        end

        def io
          tokenizer.io
        end

        def wrap_object(value, oid:, gen:)
          case value
          when ::Hash
            Eikogram::Pdf::Model::Cos::Dictionary.new(value, oid: oid, gen: gen, document: @document)
          when ::Array
            Eikogram::Pdf::Model::PdfArray.new(value, oid: oid, gen: gen, document: @document)
          else
            Eikogram::Pdf::Model::Object.new(value, oid: oid, gen: gen, document: @document)
          end
        end

        def wrap_stream(dict_value, bytes, oid:, gen:)
          dict = dict_value.is_a?(::Hash) ? dict_value : {}
          Eikogram::Pdf::Model::Cos::Stream.new(dict, stream: bytes, oid: oid, gen: gen, document: @document)
        end

        def expect_type(type)
          tok = tokenizer.next_token
          raise syntax_error("expected #{type}, got #{tok.inspect}", tok) unless tok&.type == type

          tok
        end

        def expect_keyword(name)
          tok = tokenizer.next_token
          unless tok&.type == :keyword && tok.value == name
            raise syntax_error("expected keyword #{name.inspect}, got #{tok.inspect}", tok)
          end

          tok
        end

        def syntax_error(message, token = nil)
          Eikogram::Pdf::SyntaxError.new(message, source_position: token&.position || tokenizer.pos)
        end
      end
    end
  end
end
