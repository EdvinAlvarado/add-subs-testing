(defpackage :addsubs
  (:use :cl)
  (:export :main))

(in-package :addsubs)

(defparameter *langs*
  '(("jpn" . "Japanese")
    ("eng" . "English")
    ("spa" . "Spanish")
    ("fre" . "French")
    ("chi" . "Chinese")
    ("kor" . "Korean")
    ("deu" . "German")
    ("por" . "Portuguese")
    ("ita" . "Italian")
    ("rus" . "Russian")
    ("zhs" . "Chinese Simplified")
    ("zht" . "Chinese Traditional")
    ("und" . "Undetermined")
    ("ara" . "Arabic")
    ("hin" . "Hindi")
    ("ben" . "Bengali")
    ("pan" . "Punjabi")
    ("jav" . "Javanese")
    ("tam" . "Tamil")
    ("tel" . "Telugu")
    ("vie" . "Vietnamese")
    ("urd" . "Urdu")
    ("tur" . "Turkish")
    ("tha" . "Thai")
    ("pol" . "Polish")
    ("ukr" . "Ukrainian")))


(define-condition addsubs-error (error)
  ())

(define-condition mismatch-error (addsubs-error)
  ()
  (:report (lambda (c s) (declare (ignore c)) (format s "Not the same amount of video and sub files."))))

(define-condition lang-error (addsubs-error)
  ((lang :initarg :lang :reader lang))
  (:report (lambda (c s) (format s "~a language not supported." (lang c)))))

(define-condition exit-error (addsubs-error)
  ()
  (:report (lambda (c s) (declare (ignore c)) (format s "User cancelled."))))


(defun mkvmerge-command (output-dir videofile-src language track-name subfile-src)
  "Build a mkvmerge command string."
  (format nil "mkvmerge -o ~s ~s --language 0:~a --track-name 0:~a ~a"
          (merge-pathnames videofile-src output-dir)
          videofile-src
          language
          track-name
          subfile-src))

(defun ffs-command (video sub-in sub-out)
  "Build an ffs command string."
  (format nil "ffs ~s -i ~s -o ~s" video sub-in sub-out))

(defun run-shell (command)
  "Run a shell command and return stdout as a string."
  (with-output-to-string (out)
    (uiop:run-program command
                      :output out
                      :error-output :output
                      :ignore-error-status t)))


(defun prompt-yes-no (message)
  "Prompt the user for a yes/no answer. Returns T if yes, NIL if no."
  (format t "~a (Y/n): " message)
  (force-output)
  (let ((answer (read-line)))
    (not (or (search "n" answer :test #'char-equal)
             (search "no" answer :test #'char-equal)))))

(defun directory-files (dir)
  "Return a list of filenames in DIR."
  (mapcar #'file-namestring (uiop:directory-files dir)))

(defun filter-by-extension (files ext)
  "Return files whose name contains EXT (as in the original Rust code)."
  (remove-if-not (lambda (f) (search ext f :test #'string=)) files))


(defun addsubs/options ()
  "Returns the options for the addsubs command."
  (list
   (clingon:make-option
    :string
    :description "Directory containing video and subtitle files"
    :short-name #\d
    :long-name "dir"
    :initial-value "."
    :key :dir)
   (clingon:make-option
    :string
    :description "Video file extension"
    :short-name #\v
    :long-name "videoformat"
    :initial-value "mkv"
    :key :videoformat)
   (clingon:make-option
    :string
    :description "Subtitle file extension"
    :short-name #\s
    :long-name "subformat"
    :initial-value "srt"
    :key :subformat)
   (clingon:make-option
    :string
    :description "Subtitle language code"
    :short-name #\l
    :long-name "lang"
    :initial-value "jpn"
    :key :lang)
   (clingon:make-option
    :flag
    :description "Synchronize subtitle timestamps with ffs before muxing"
    :short-name #\S
    :long-name "sync"
    :initial-value nil
    :key :sync)))

(defun addsubs/handler (cmd)
  "Handler for the addsubs command."
  (let* ((dir (clingon:getopt cmd :dir))
         (videoformat (clingon:getopt cmd :videoformat))
         (subformat (clingon:getopt cmd :subformat))
         (lang (clingon:getopt cmd :lang))
         (sync (clingon:getopt cmd :sync))
         (language (or (cdr (assoc lang *langs* :test #'string=))
                       (error 'lang-error :lang lang)))
         (files (directory-files dir))
         (videofiles (sort (filter-by-extension files videoformat) #'string<))
         (subfiles (sort (filter-by-extension files subformat) #'string<)))
    (when (/= (length videofiles) (length subfiles))
      (error 'mismatch-error))

    ;; Print pairs
    (format t "Joining sub files to these video files.~%")
    (mapc (lambda (sub vid)
            (format t "~a	~a~%" sub vid))
          subfiles videofiles)

    ;; User confirmation
    (unless (prompt-yes-no "Are these pairs correct?")
      (error 'exit-error))

    ;; Create output folder
    (let ((output-dir (merge-pathnames "output/" dir)))
      (ensure-directories-exist output-dir)

      ;; Run commands
      (mapcar (lambda (sub vid)
                (format t "Multiplexing ~a~%" vid)
                (when sync
                  (run-shell (ffs-command vid sub sub)))
                (let ((cmd (mkvmerge-command output-dir vid lang language sub)))
                  (run-shell cmd)))
              subfiles videofiles))))

(defun addsubs/command ()
  "A command to add subtitles to video files."
  (clingon:make-command
   :name "addsubs"
   :description "Add subtitle tracks to video files using mkvmerge"
   :version "0.1.0"
   :authors '("EdvinAlvarado")
   :license "MIT"
   :options (addsubs/options)
   :handler #'addsubs/handler))

(defun main ()
  "The main entrypoint of our CLI program."
  (let ((app (addsubs/command)))
    (handler-case
        (clingon:run app)
      (addsubs-error (e)
        (format *error-output* "Error: ~a~%" e)
        (uiop:quit 1))
      (error (e)
        (format *error-output* "Unexpected error: ~a~%" e)
        (uiop:quit 1)))))


