# frozen_string_literal: true

module Eikogram
  module Pdf
    class Document
      class Metadata
        attr_reader :document

        def initialize(document)
          @document = document
        end

        # The Info fields are plain methods on purpose. A method defined by
        # `define_method` carries the defining block as an unshareable Proc,
        # and Ruby refuses to call it from a worker Ractor ("defined with an
        # un-shareable Proc in a different Ractor").
        def title; read_field(:Title); end
        def title=(value); write_field(:Title, value); end

        def author; read_field(:Author); end
        def author=(value); write_field(:Author, value); end

        def subject; read_field(:Subject); end
        def subject=(value); write_field(:Subject, value); end

        def keywords; read_field(:Keywords); end
        def keywords=(value); write_field(:Keywords, value); end

        def creator; read_field(:Creator); end
        def creator=(value); write_field(:Creator, value); end

        def producer; read_field(:Producer); end
        def producer=(value); write_field(:Producer, value); end

        def creation_date; read_field(:CreationDate); end
        def creation_date=(value); write_field(:CreationDate, value); end

        def mod_date; read_field(:ModDate); end
        def mod_date=(value); write_field(:ModDate, value); end

        def trapped; read_field(:Trapped); end
        def trapped=(value); write_field(:Trapped, value); end

        def [](field)
          read_field(field)
        end

        def []=(field, value)
          write_field(field, value)
        end

        def to_xmp
          begin
            packet = Eikogram::Pdf::XMP::Packet.new
          rescue StandardError
            return ""
          end
          title = read_field(:Title)
          packet.title = title if title
          packet.to_xmp
        end

        private

        def read_field(field)
          info = info_dict
          return nil unless info

          raw = info.value[field]
          return nil if raw.nil?

          # Info values are text strings (s7.9.2.2): they may arrive as
          # UTF-16BE+BOM or PDFDocEncoding bytes (decryption hands back
          # wire bytes). Decode rather than relabel the encoding.
          Eikogram::Pdf::Model::Cos::TextString.decode(raw)
        end

        def write_field(field, value)
          info = info_dict(create: true)
          info.value[field] = value.to_s
        end

        def info_dict(create: false)
          return @cached_info if defined?(@cached_info) && @cached_info

          trailer = document.trailer
          ref = trailer ? trailer[:Info] : nil
          obj = ref ? document.object(ref) : nil

          if obj.nil? && create
            obj = document.add({}, type: Eikogram::Pdf::Model::Type::Info)
            document.trailer[:Info] = obj.ref
          end
          @cached_info = obj
        end
      end
    end
  end
end
