require "open3"

module Varydn
  module Audit
    # What git knows about a checkout, read through `git ls-files`. Paths are
    # relative to the directory given, which may sit inside a larger checkout.
    class GitIndex
      def initialize(directory)
        @directory = Pathname(directory)
      end

      # A checkout git refuses to read (dubious ownership, a corrupt index)
      # raises rather than answering no, so the caller never falls back to a
      # filesystem walk that would open every ignored file.
      def work_tree?
        return false unless @directory.realpath.ascend.any? { |ancestor| ancestor.join(".git").exist? }

        git("rev-parse", "--is-inside-work-tree").strip == "true"
      end

      def tracked
        paths("--cached")
      end

      # Counted with --directory, so a wholly untracked or ignored directory
      # is one entry, not every file under it.
      def untracked_count
        paths("--others", "--exclude-standard", "--directory").size
      end

      def ignored_count
        paths("--others", "--ignored", "--exclude-standard", "--directory").size
      end

      private

      def paths(*flags)
        git("ls-files", "-z", *flags).split("\0".b).map { |path| path.force_encoding(Encoding::UTF_8) }
      end

      # fsmonitor is disabled because a repository's config can name a command
      # for it, and listing files should never run one. Output is read as
      # bytes: git writes paths as the filesystem holds them, and reading them
      # in the locale's encoding fails on any non ASCII path under LANG=C.
      def git(*)
        output, error, status = Open3.capture3("git", "-c", "core.fsmonitor=false", "-C", @directory.to_s, *,
                                               binmode: true)
        return output if status.success?

        raise Error, "git could not read #{@directory}: #{error.lines.first.to_s.strip}"
      rescue Errno::ENOENT
        raise Error, "#{@directory} is a git checkout, but git is not installed"
      end
    end
  end
end
