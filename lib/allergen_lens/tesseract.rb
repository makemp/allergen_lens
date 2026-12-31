require "open3"

module AllergenLens
  # Reads the text out of a photo with the tesseract command line tool.
  class Tesseract
    # Checked against the file's own bytes, not its name or claimed type. This
    # matters: tesseract treats a text file as a list of paths to open.
    SIGNATURES = [ /\A\xFF\xD8\xFF/n, /\A\x89PNG\r\n\x1A\n/n, /\ARIFF.{4}WEBP/mn ].freeze

    def initialize(config = AllergenLens.config)
      @config = config
    end

    def read(path)
      verify(path)
      run(@config.tesseract_command, File.expand_path(path), "stdout", "-l", @config.ocr_language)
    end

    private
      def verify(path)
        raise InputError, "That photo is too large." if File.size(path) > @config.max_image_bytes

        header = File.binread(path, 12).to_s
        return if SIGNATURES.any? { |signature| header.match?(signature) }

        raise InputError, "Please use a JPEG, PNG or WebP photo."
      end

      def run(*command)
        Open3.popen3(*command) do |stdin, stdout, stderr, process|
          stdin.close
          output = Thread.new { stdout.read }
          errors = Thread.new { stderr.read }

          unless process.join(@config.ocr_timeout)
            Process.kill("KILL", process.pid)
            [ output, errors ].each(&:join)
            raise OcrError, "Reading the photo took too long."
          end
          raise OcrError, "The photo could not be read. #{errors.value.lines.last}".strip unless process.value.success?

          output.value.force_encoding(Encoding::UTF_8).scrub(" ").strip
        end
      rescue Errno::ENOENT
        raise OcrError, "Tesseract is not installed."
      end
  end
end
