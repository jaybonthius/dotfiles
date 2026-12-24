#!tuna
(plugin mixed-buffer)
(import (buffers) (document) (views) (ui) (faces) (commands) (keys) (web) (haml) (tables))

;; *mixed* is a test buffer for scrolling: text and non-text nodes of
;; very different heights, nested, uniform and irregular, some whose
;; height changes after they are drawn. Its content is the same every
;; time, from a fixed linear congruential sequence.

(define buffer-name "*mixed*")

(define words
  '#("tuna" "buffer" "node" "view" "layout" "scroll" "anchor" "height" "measure" "browser"
     "server" "morph" "frame" "window" "emacs" "redisplay" "point" "mark" "region" "column"
     "tree" "text" "proportional" "monospace" "wrapped" "paragraph" "item" "spacer" "placement"
     "client" "report" "fling" "thumb" "sizer" "reload" "restore" "fold" "narrow" "strip"))

(define %seed 11)

(define (random! bound)
  (set! %seed (mod (+ (* %seed 1103515245) 12345) 2147483648))
  (mod (quotient %seed 65536) bound))

(define (some-words n)
  (let loop ([i 1] [acc (vector-ref words (random! (vector-length words)))])
    (if (>= i n)
        acc
        (loop (+ i 1) (string-append acc " " (vector-ref words (random! (vector-length words))))))))

(define (draw-page node view)
  (haml (:article.mixed (views:draw-children view node))))

(define (draw-heading node view)
  (haml (:h2.mixed-heading (views:draw-children view node))))

(define (draw-code node view)
  (haml (:div.mixed-code (views:draw-children view node))))

(define (draw-box node view)
  (haml (:section.mixed-box ([data-depth (document:node-attribute node 'depth 0)])
          (views:draw-children view node))))

(define (draw-row node view)
  (haml (:div.mixed-row
          (:span.mixed-row-number (number->string (document:node-attribute node 'n 0)))
          (:span (document:node-attribute node 'label "")))))

(define (draw-card node view)
  (haml (:div.mixed-card ([style "--mixed-card-block-size:" (document:node-attribute node 'height 80) "px"])
          (:h3 (document:node-attribute node 'title ""))
          (:p (document:node-attribute node 'body ""))
          (:p.mixed-tags (document:node-attribute node 'tags "")))))

(define (draw-table node view)
  (let ([rows (document:node-attribute node 'rows 10)])
    (haml (:table.mixed-table
            (:thead (:tr (:th "#") (:th "name") (:th "kind") (:th "height") (:th "note")))
            (:tbody
              (map (lambda (i)
                     (haml (:tr (:td (number->string (+ i 1)))
                                (:td (string-append "item-" (number->string (+ i 1))))
                                (:td (vector-ref words (mod (* i 7) (vector-length words))))
                                (:td (number->string (+ 20 (mod (* i 37) 200))))
                                (:td (vector-ref words (mod (* i 11) (vector-length words)))))))
                   (iota rows)))))))

(define (draw-figure node view)
  (haml (:figure.mixed-figure ([style "--mixed-figure-block-size:" (document:node-attribute node 'height 240) "px"])
          (:figcaption (document:node-attribute node 'caption "")))))

;; The image has no size until the browser decodes it, after the morph
;; puts it on the page.
(define (draw-image node view)
  (let ([h (document:node-attribute node 'height 300)])
    (haml (:figure.mixed-image
            (:img ([alt "a late image"]
                   [src (string-append
                          "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='600' height='"
                          (number->string h)
                          "'><rect width='100%25' height='100%25' fill='%23668'/><text x='20' y='40' font-size='28' fill='white'>"
                          (document:node-attribute node 'caption "") "</text></svg>")]))
            (:figcaption (document:node-attribute node 'caption ""))))))

;; Grows from 2 lines to its full height 1.5 s after each time its
;; element is made, as an image or embed that loads late does.
(define (draw-late node view)
  (haml (:div.mixed-late ([style "--mixed-late-block-size:" (document:node-attribute node 'height 400) "px"])
          (document:node-attribute node 'caption ""))))

(define (draw-details node view)
  (haml (:details.mixed-details
          (:summary (document:node-attribute node 'summary ""))
          (:p (document:node-attribute node 'body "")))))

(buffers:define-kind page (content nodes) (draw draw-page))
(buffers:define-kind prose)
(buffers:define-kind heading (draw draw-heading))
(buffers:define-kind code (draw draw-code))
(buffers:define-kind box (content nodes) (draw draw-box))
(buffers:define-kind row (content atom) (draw draw-row))
(buffers:define-kind card (content atom) (draw draw-card))
(buffers:define-kind table (content atom) (draw draw-table))
(buffers:define-kind figure (content atom) (draw draw-figure))
(buffers:define-kind image (content atom) (draw draw-image))
(buffers:define-kind late (content atom) (draw draw-late))
(buffers:define-kind details (content atom) (draw draw-details))
(buffers:define-kind rows (content nodes))
(buffers:define-layer code-faces)

(define (paragraph n)
  (string-append (some-words n) ".\n"))

(define (long-line n)
  (string-append (some-words n) " (one line of " (number->string n) " words, wrapped by the view).\n"))

(define (numbered-lines from n)
  (let loop ([i (+ from n -1)] [acc '()])
    (if (< i from)
        (apply string-append acc)
        (loop (- i 1) (cons (string-append "Line " (number->string i) " of plain text: " (some-words 6) "\n") acc)))))

(define code-text
  "(define (scroll-to! view position alignment)\n  (let ([doc (buffers:document (views:buffer view))])\n    (if (eq? alignment 'top)\n        (place! view position 0)\n        (place! view position (center-offset view)))))\n")

(define (code-lines n)
  (let loop ([i 0] [acc '()])
    (if (= i n)
        (apply string-append (reverse acc))
        (loop (+ i 1)
              (cons (string-append (make-string (* 2 (random! 4)) #\space)
                                   "(" (some-words (+ 1 (random! 6))) ")\n")
                    acc)))))

(define (card-datum n)
  (card `((title . ,(string-append "Card " (number->string n) ": " (some-words 3)))
          (body . ,(some-words (+ 5 (random! 60))))
          (tags . ,(some-words 3))
          (height . ,(+ 60 (random! 340))))))

(define (nested depth)
  (if (= depth 0)
      (prose '() (string-append "Innermost text, eight boxes deep. " (some-words 30) "\n"))
      (box `((depth . ,depth))
           (prose '() (string-append "Box at depth " (number->string depth) ": " (some-words 12) "\n"))
           (nested (- depth 1))
           (card-datum depth)
           (prose '() (string-append "After the box inside depth " (number->string depth) ".\n")))))

(define (uniform-rows n)
  (apply rows '()
         (map (lambda (i) (row `((n . ,(+ i 1)) (label . ,(some-words 4))))) (iota n))))

(define (irregular-run n)
  (map (lambda (i)
         (case (random! 6)
           [(0) (prose '() (paragraph (+ 5 (random! 120))))]
           [(1) (code '() (code-lines (+ 2 (random! 12))))]
           [(2) (card-datum (+ i 1))]
           [(3) (figure `((height . ,(+ 20 (random! 500)))
                          (caption . ,(string-append "Figure " (number->string (+ i 1))))))]
           [(4) (row `((n . ,(+ i 1)) (label . ,(some-words 2))))]
           [else (heading '() (string-append "Irregular " (number->string (+ i 1)) ": " (some-words 3) "\n"))]))
       (iota n)))

(define (sections n)
  (apply append
         (map (lambda (i)
                (list (heading '() (string-append "Section " (number->string (+ i 1)) ". " (some-words 4) "\n"))
                      (case (random! 4)
                        [(0) (prose '() (long-line (+ 10 (random! 80))))]
                        [(1) (code '() (code-lines (+ 2 (random! 13))))]
                        [(2) (card-datum (+ i 1))]
                        [else (figure `((height . ,(+ 60 (random! 301)))
                                        (caption . ,(string-append "Picture " (number->string (+ i 1))))))])))
              (iota n))))

(define (page-datum)
  (set! %seed 11)
  (apply page '()
    (append
      (list
        (heading '() "*mixed*: a buffer for trying scrolling\n")
        (prose '()
          "Text and other nodes of very different heights, one under another. Each part below names what it tests.\n"
          (long-line 120)
          (long-line 300)
          "\n")
        (heading '() "1. Plain text, 200 lines\n")
        (prose '() (numbered-lines 1 200))
        (heading '() "2. A code block, unwrapped, with faces\n")
        (code '() code-text (code-lines 60))
        (heading '() "3. A run of 400 uniform rows (atoms, no newline between them)\n")
        (uniform-rows 400)
        (heading '() "4. A ui:list of 300 rows, all shown\n")
        (ui:list '((rows . all)))
        (heading '() "5. A ui:list of 400 rows, 10 shown\n")
        (ui:list '((rows . some)))
        (heading '() "6. A table of 60 rows, one atom\n")
        (table '((rows . 60)))
        (heading '() "7. Tall cards, taller than a view\n")
        (card '((title . "A card 1,500 px tall") (body . "It is one atom.") (tags . "tall") (height . 1500)))
        (card '((title . "A card 900 px tall") (body . "It is one atom.") (tags . "tall") (height . 900)))
        (heading '() "8. A figure of fixed height and an image that sizes itself when decoded\n")
        (figure '((height . 240) (caption . "A 240 px figure")))
        (image '((height . 420) (caption . "An image 420 px tall")))
        (heading '() "9. Boxes nested eight deep\n")
        (nested 8)
        (heading '() "10. Heights that change after drawing\n")
        (late '((height . 600) (caption . "This block grows to 600 px 1.5 s after it is drawn.")))
        (details '((summary . "A details element: open it") (body . "Its body adds height the server never drew.")))
        (prose '() (paragraph 40))
        (heading '() "11. A run of 300 irregular blocks\n"))
      (irregular-run 300)
      (list (heading '() "12. 1,500 sections: a heading and then a paragraph, code, a card or a picture\n"))
      (sections 1500)
      (list (prose '() "The end of *mixed*.\n")))))

(define (find-nodes b match?)
  (let ([doc (buffers:document b)] [found '()])
    (let walk ([n (document:token doc 0)])
      (document:for-each-child n 0 (document:length doc)
        (lambda (child at)
          (when (document:node? child)
            (when (match? child) (set! found (cons child found)))
            (unless (document:atom? child) (walk child))))))
    (reverse found)))

(define list-kind (car (ui:list '())))
(define code-kind (car (code '())))

(define (list-named b name)
  (car (find-nodes b (lambda (n) (and (eq? (document:node-kind n) list-kind)
                                      (eq? (document:node-attribute n 'rows) name))))))

(define all-rows
  (let ([v (make-vector 300)])
    (do ([i 0 (+ i 1)]) ((= i 300) v)
      (vector-set! v i (cons (string-append "List row " (number->string (+ i 1))) (string-append (number->string (+ i 1)) " of 300"))))))

(define some-rows
  (let ([v (make-vector 400)])
    (do ([i 0 (+ i 1)]) ((= i 400) v)
      (vector-set! v i (cons (string-append "Row " (number->string (+ i 1))) (string-append (number->string (+ i 1)) " of 400"))))))

(define (draw-list-row r)
  (ui:row (ui:label (car r)) (ui:label (cdr r) "ui-showcase-muted")))

(define (fill-lists! b)
  (ui:set-rows! b (list-named b 'all) 300 (lambda (i) (draw-list-row (vector-ref all-rows i))) values)
  (ui:set-rows! b (list-named b 'some) 400 (lambda (i) (draw-list-row (vector-ref some-rows i))) values))

;; Each word in parentheses that follows an opening one is faced as a
;; keyword, so the code block carries spans.
(define (add-code-faces! b)
  (let ([layer (buffers:layer b code-faces)] [doc (buffers:document b)])
    (for-each
      (lambda (node)
        (let ([s (document:node-start node)] [e (document:node-end node)])
          (let loop ([p (+ s 1)])
            (when (< p (- e 1))
              (if (eqv? (document:token doc p) #\()
                  (let find-end ([q (+ p 1)])
                    (let ([t (document:token doc q)])
                      (if (and (char? t) (char-alphabetic? t))
                          (find-end (+ q 1))
                          (begin
                            (when (> q (+ p 1))
                              (buffers:add-span! layer (+ p 1) q (list (cons 'face faces:keyword))))
                            (loop q)))))
                  (loop (+ p 1)))))))
      (find-nodes b (lambda (n) (eq? (document:node-kind n) code-kind))))))

(define (make-mixed)
  (let ([b (buffers:make buffer-name (page-datum))])
    (fill-lists! b)
    (add-code-faces! b)
    (buffers:set-modified! b #f)
    b))

(define (mixed)
  (let ([b (buffers:find buffer-name)])
    (or (and b (eq? (document:node-kind (document:token (buffers:document b) 0)) (car (page '()))) b)
        (make-mixed))))

(commands:define-command (show)
  "Shows *mixed*, a long buffer of text and other nodes of very different heights, for trying scrolling."
  (let ([v (views:current)])
    (unless v
      (assertion-violation 'mixed-buffer:show "no view is current"))
    (views:set-buffer! v (mixed))))

(define heading-kind (car (heading '())))

(define (string-prefix? prefix s)
  (and (<= (string-length prefix) (string-length s))
       (string=? prefix (substring s 0 (string-length prefix)))))

;; Point goes inside the heading, so the view, which keeps point in
;; view, shows it at the top.
(define (goto-heading! who prefix)
  (let* ([v (views:current)] [b (and v (views:buffer v))])
    (unless (and b (string=? (buffers:name b) buffer-name))
      (assertion-violation who "the current view does not show *mixed*"))
    (let* ([doc (buffers:document b)]
           [h (find-nodes b (lambda (n)
                              (and (eq? (document:node-kind n) heading-kind)
                                   (string-prefix? prefix (document:text doc (+ (document:node-start n) 1)
                                                                         (- (document:node-end n) 1))))))])
      (when (null? h)
        (assertion-violation who "no such heading" prefix))
      (views:set-point! v (+ (document:node-start (car h)) 1))
      (views:place! v (views:point v) (views:edge start)))))

(commands:define-command (goto-part [n (commands:prefix-number)])
  "Puts the heading of part n of *mixed* at the top of the view, with point in it."
  (goto-heading! 'mixed-buffer:goto-part (string-append (number->string n) ". ")))

(commands:define-command (goto-section [n (commands:prefix-number)])
  "Puts the heading of section n of *mixed*'s last part at the top of the view, with point in it."
  (goto-heading! 'mixed-buffer:goto-section (string-append "Section " (number->string n) ". ")))

(keys:bind! keys:global "C-c M" show)
(tables:set! web:stylesheets 'mixed-buffer "mixed-buffer.css")

;; The lists' rows are this module's, so a *mixed* made before a reload
;; gets them again.
(let ([b (buffers:find buffer-name)])
  (when (and b (eq? (document:node-kind (document:token (buffers:document b) 0)) (car (page '()))))
    (fill-lists! b)))
