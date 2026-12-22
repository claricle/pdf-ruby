# frozen_string_literal: true

module Eikogram
  module Pdf
    module XMP
      autoload :Packet, "eikogram/pdf/xmp/packet"
      autoload :Schemas, "eikogram/pdf/xmp/schemas"
    end
  end
end

Eikogram::Pdf::Document.prepend(Module.new do
  def write(path = nil, io: nil)
    sync_xmp_metadata! unless self.io
    super
  end

  private

  def sync_xmp_metadata!
    # PDF/A files must carry an XMP metadata stream even without a
    # document title; sync whenever a PDF/A identification is set.
    return sync_pdfa_metadata! if pdfa_part

    info = trailer&.[](:Info)
    return unless info

    info_obj = object(info)
    return unless info_obj

    title = info_obj.value[:Title]
    return unless title

    packet = begin
      xmp
    rescue StandardError
      nil
    end
    return unless packet

    xmp_data = packet.to_xmp
    stream = add(
      { Type: :Metadata, Subtype: :XML, Length: xmp_data.bytesize },
      type: Eikogram::Pdf::Model::Cos::Stream
    )
    stream.stream = xmp_data
    catalog.value[:Metadata] =
      stream.ref
  end

  def sync_pdfa_metadata!
    packet = begin
      xmp
    rescue StandardError
      nil
    end
    return unless packet

    xmp_data = packet.to_xmp
    stream = add(
      { Type: :Metadata, Subtype: :XML, Length: xmp_data.bytesize },
      type: Eikogram::Pdf::Model::Cos::Stream
    )
    stream.stream = xmp_data
    catalog.value[:Metadata] =
      stream.ref
  end
end)
