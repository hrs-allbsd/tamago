;;; cl-lib-tests.el --- CL migration regressions -*- lexical-binding: t; -*-
(require 'ert)
(require 'cl-lib)
(add-to-list 'load-path
             (expand-file-name (or (getenv "TAMAGO_TEST_SOURCE") "..")
                               (file-name-directory load-file-name)))
(require 'egg)
(require 'its/hira)

(ert-deftest tamago-cl-lib-no-obsolete-cl ()
  "Loading Tamago and the tests must not bring in obsolete cl.el."
  (should-not (featurep 'cl)))

(ert-deftest tamago-cl-lib-map-compaction-preserves-input ()
  "Exercise cl-list* in the compactor and type through the rebuilt map."
  (let* ((original (copy-tree its-hira-map t))
         (its-compaction-enable t)
         (rebuilt (its-map-rebuild (its-map-compaction (copy-tree its-hira-map t)))))
    (should (equal original rebuilt))
    (dolist (map (list original rebuilt))
      (let ((its-hira-map map))
        (dolist (sample '(("kana" . "かな") ("kyou" . "きょう")
                          ("gakkou" . "がっこう") ("nihongo" . "にほんご")))
          (with-temp-buffer
            (its-select-hiragana)
            (its-start (aref (car sample) 0) nil)
            (dolist (key (string-to-list (substring (car sample) 1)))
              (let ((last-command-event key)) (its-self-insert-char)))
            (its-exit-mode)
            (should (equal (buffer-string) (cdr sample)))))))))
