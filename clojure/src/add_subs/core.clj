(ns add-subs.core
  (:require [clojure.java.shell :as shell]
            [clojure.string :as str]
            [clojure.tools.cli :as cli])
  (:import [java.io File])
  (:gen-class))

(def ^:private langs
  {"jpn" "Japanese"
   "eng" "English"
   "spa" "Spanish"
   "fre" "French"
   "chi" "Chinese"
   "kor" "Korean"
   "deu" "German"
   "por" "Portuguese"
   "ita" "Italian"
   "rus" "Russian"
   "zhs" "Chinese Simplified"
   "zht" "Chinese Traditional"
   "und" "Undetermined"
   "ara" "Arabic"
   "hin" "Hindi"
   "ben" "Bengali"
   "pan" "Punjabi"
   "jav" "Javanese"
   "tam" "Tamil"
   "tel" "Telugu"
   "vie" "Vietnamese"
   "urd" "Urdu"
   "tur" "Turkish"
   "tha" "Thai"
   "pol" "Polish"
   "nld" "Dutch"
   "ukr" "Ukrainian"})

(defn- mkvmerge [output-dir videofile language track-name subfile]
  (let [lang (str "0:" language)
        track (str "0:" track-name)
        videofile-out (str output-dir File/separator videofile)]
    {:cmd "mkvmerge"
     :args ["-o" videofile-out videofile "--language" lang "--track-name" track subfile]}))

(defn- ffs [video sub-in sub-out]
  {:cmd "ffs"
   :args [video "-i" sub-in "-o" sub-out]})

(defn- run-cmd [dir {:keys [cmd args]}]
  (apply shell/sh cmd args :dir (File. dir)))

(defn add-subs [{:keys [dir videoformat subformat lang sync]}]
  (let [language (or (get langs lang)
                     (throw (ex-info (str lang " language not supported.") {:lang lang})))
        files (or (.listFiles (File. dir))
                  (throw (ex-info (str "Directory not found: " dir) {})))
        videofiles (->> files
                        (filter #(str/includes? (.getName %) videoformat))
                        (map #(.getName %))
                        sort)
        subfiles (->> files
                      (filter #(str/includes? (.getName %) subformat))
                      (map #(.getName %))
                      sort)]
    (when (not= (count videofiles) (count subfiles))
      (throw (ex-info "Not the same amount of video and sub files." {})))

    (println "Joining sub files to these video files.")
    (doseq [[sub vid] (map vector subfiles videofiles)]
      (println sub "\t" vid))

    (print "Are these pairs correct? (Y/n): ")
    (flush)
    (let [answer (read-line)]
      (when (str/includes? answer "n")
        (throw (ex-info "User cancelled." {}))))

    (let [output-dir "output"]
      (.mkdirs (File. dir output-dir))
      (->> (map vector subfiles videofiles)
           (map (fn [[sub vid]]
                  (future
                    (when sync
                      (run-cmd dir (ffs vid sub sub)))
                    (println "Multiplexing" vid)
                    (run-cmd dir (mkvmerge output-dir vid lang language sub))))))
           doall
           (map deref)
           doall)))

(def cli-options
  [["-d" "--dir DIR" "Directory with the video and sub files."
    :default "."]
   ["-v" "--videoformat FORMAT" "Video file extension."
    :default "mkv"]
   ["-s" "--subformat FORMAT" "Sub file extension."
    :default "srt"]
   ["-l" "--lang LANG" "ISO 639-2 language abbreviation."
    :default "jpn"]
   ["-S" "--sync" "Synchronize subtitles using ffs."
    :default false]
   ["-h" "--help"]])

(defn -main [& args]
  (let [{:keys [options errors summary]} (cli/parse-opts args cli-options)]
    (cond
      (:help options) (println summary)
      errors (do (println errors) (System/exit 1))
      :else (try
              (doseq [result (add-subs options)]
                (println (:out result)))
              (catch Exception e
                (println (.getMessage e))
                (System/exit 1))))))
