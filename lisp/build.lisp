;;;; build.lisp
(require :asdf)

;; Load Quicklisp if available
(let ((quicklisp-init (merge-pathnames "quicklisp/setup.lisp"
                                       (user-homedir-pathname))))
  (when (probe-file quicklisp-init)
    (load quicklisp-init)))

;; Load the .asd file from the same directory as this build script
(asdf:load-asd (merge-pathnames "addsubs.asd" *load-pathname*))

;; Load the project
(asdf:load-system :addsubs)

;; Save executable
(sb-ext:save-lisp-and-die
 "addsubs"
 :executable t
 :toplevel #'addsubs:main
 :compression 9
 :purify t)

