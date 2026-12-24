# frozen_string_literal: true

module Eikogram
  module Pdf
    # Parse and validate PDF bytes or IO, returning a lens-diagnostics-v1 report.
    # The optional profile is a Conformance::RuleSet, for example
    # Conformance::PdfA.profiles.fetch(:a2b). Without it, only parsing and
    # structural validation run. Warnings alone do not invalidate a report.
    class Lens
      # Ruby 3.4 made `require` usable inside a worker Ractor.
      WORKER_REQUIRE = (RUBY_VERSION.split(".").map(&:to_i) <=> [3, 4]) >= 0
      private_constant :WORKER_REQUIRE

      LENS_CORE_REQUIRED = 'Eikogram::Pdf::Lens requires the optional lens_core gem; add gem "lens_core", ' \
                           'github: "claricle/lens_core", branch: "main" to your Gemfile'
      private_constant :LENS_CORE_REQUIRED

      def self.validate(input, profile: nil)
        new(profile: profile).validate(input)
      end

      def initialize(profile: nil)
        require_lens_core
        @profile = profile
      rescue LoadError => e
        raise unless e.path == "lens_core"

        raise LoadError, LENS_CORE_REQUIRED
      end

      def validate(input)
        diagnostics = collect_diagnostics(input)
        LensCore::Report.new(
          producer: LensCore::Producer.new(name: "eikogram-pdf", version: Eikogram::Pdf::VERSION),
          profile: LensCore::Profile.new(id: @profile ? @profile.name : "PDF"),
          valid: diagnostics.none?(&:error?), diagnostics: diagnostics
        )
      end

      private

      # `require` raises in a worker Ractor before Ruby 3.4 (RubyGems'
      # activation monitor is unshareable), so a worker on those rubies
      # relies on the main Ractor having loaded lens_core first; from 3.4
      # on the worker requires it itself.
      def require_lens_core
        if Ractor.current != Ractor.main && !WORKER_REQUIRE
          raise LoadError, LENS_CORE_REQUIRED unless defined?(LensCore::Report)

          return
        end

        require "lens_core"
      end

      def collect_diagnostics(input)
        diagnostics = []
        document = Eikogram::Pdf.parse(input, config: { "source.recover_malformed" => false })
        diagnostics = Validator.validate(document).map do |message|
          structural_diagnostic(message)
        end
        if @profile
          diagnostics.concat(@profile.validate(document).violations.map do |violation|
            conformance_diagnostic(violation)
          end)
        end
        diagnostics
      rescue Eikogram::Pdf::Error => e
        diagnostics << error_diagnostic(e)
      end

      def structural_diagnostic(message)
        oid = message[/\A(?:Page|object) (\d+)\b/, 1]
        LensCore::Diagnostic.new(
          severity: "error", kind: "pdf.validation", requirement_id: "pdf.validation",
          message: message, location: object_location(oid&.to_i)
        )
      end

      def conformance_diagnostic(violation)
        LensCore::Diagnostic.new(
          severity: violation.severity.to_s, kind: violation.rule_id.to_s,
          requirement_id: violation.spec_clause || violation.rule_id.to_s,
          message: violation.message, location: object_location(violation.object)
        )
      end

      def error_diagnostic(error)
        position = error.source_position if error.respond_to?(:source_position)
        kind = error.is_a?(Eikogram::Pdf::ParseError) ? "pdf.parse" : "pdf.validation"
        location = if position.is_a?(Integer)
                     LensCore::Location.binary(byte_offset: position)
                   elsif position.is_a?(Hash)
                     object_location(position["object"])
                   elsif error.respond_to?(:oid)
                     object_location(error.oid)
                   end
        LensCore::Diagnostic.new(
          severity: "error", kind: kind, requirement_id: kind,
          message: error.message, location: location,
          context: position ? { "source_position" => position } : {}
        )
      end

      def object_location(object)
        return if object.nil?

        oid = object.respond_to?(:oid) ? object.oid : object
        if oid.is_a?(Integer)
          LensCore::Location.binary(record_index: oid, record_type: "object")
        else
          LensCore::Location.binary(record_type: object.to_s)
        end
      end
    end
  end
end
