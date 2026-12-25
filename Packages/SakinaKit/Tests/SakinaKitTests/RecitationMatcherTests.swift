import Foundation
@testable import SakinaKit
import Testing

struct RecitationMatcherTests {
    private static let matcher = RecitationMatcher(reciters: Recitations.reciters)
    private static let husary = "mahmoud-husary/r1"
    private static let alafasy = "mishary-alafasy/r1"

    private func kind(_ title: String, _ artist: String, album: String = "", _ length: TimeInterval) -> TrackKind {
        Self.matcher.kind(of: TrackInfo(title: title, artist: artist, album: album, length: length))
    }

    private func length(_ reciter: Reciter.ID, _ surah: Int) throws -> TimeInterval {
        try #require(Recitations.reciters.first { $0.id == reciter }).length(ofSurah: surah)
    }

    @Test(arguments: [
        ("Surat Al Mulk", "El sheikh Al Hussary", 673, .recitation(reciter: "mahmoud-husary/r1", surah: 67)),
        ("Surat Ar Rahman", "El sheikh Al Hussary", 1030, .recitation(reciter: "mahmoud-husary/r1", surah: 55)),
        ("Surat Al Kahf", "Mohamed Siddiq El-Minshawi", 2102, .recitation(reciter: "muhammad-minshawi/r1", surah: 18)),
        ("Yasin Suresi", "Mohamed Siddiq El-Minshawi", 953, .recitation(reciter: "muhammad-minshawi/r1", surah: 36)),
        ("Surah Yaseen", "Maher Al Mueaqly", 697, .recitation(reciter: "maher-muaiqly/r1", surah: 36)),
        ("067 - Al-Mulk", "Mishary Rashid Alafasy", 455.47, .recitation(reciter: "mishary-alafasy/r1", surah: 67)),
        ("سورة الملك", "محمود خليل الحصري", 673, .recitation(reciter: "mahmoud-husary/r1", surah: 67)),
        ("Al-Mulk (الملك)", "Mahmoud Khalil Al-Hussary", 651, .unknownRecitation),
        ("Surah Al-Mulk", "Abdul Rahman Al-Sudais", 357, .unknownRecitation),
        ("Surah Al Mulk", "Someone Else", 455, .unknownRecitation),
        ("Holy Quran, part 3", "Various", 1200, .unknownRecitation),
        ("القمر", "مطرب", 240, .song),
        ("Maryam", "A Singer", 200, .song),
        ("Yellow", "A Band", 260, .song),
    ] as [(String, String, Double, TrackKind)])
    func recognises(title: String, artist: String, length: Double, kind: TrackKind) {
        #expect(self.kind(title, artist, length) == kind)
    }

    @Test(arguments: [
        ("067 Al-Mulk", 67), ("67. Surah Al-Mulk", 67), ("Surah 67", 67), ("Surah No. 67 - Al Mulk", 67),
        ("سورة الملك كاملة", 67), ("٠٦٧ - سورة الملك", 67), ("سُورَةُ المُلْكِ", 67), ("Sourate 67 : Al-Moulk", 67),
        ("Sourate Al Waqi'a", 56), ("Sourate Ach-Chams", 91), ("Sourate Youssef", 12), ("Surat-ul-Mulk", 67),
        ("Suratul Baqarah", 2), ("Surah AlFatiha", 1), ("Surah Annas", 114), ("Surah An-Nisa", 4),
        ("Sure 36 Yasin", 36), ("Sure Al-Kahf", 18), ("Vakıa Suresi", 56), ("Mülk Suresi", 67), ("Şems Suresi", 91), ("Surat Asy-Syams", 91),
        ("Surah Ya-Sin", 36), ("Surah Ta Ha", 20), ("Surah Al-e-Imran", 3), ("سورة آل عمران", 3),
        ("سورة الإسراء", 17), ("سوره الاسرا", 17), ("سورة ق", 50), ("سورة ص", 38), ("سورة يسٓ", 36),
        ("Surah Al-Fat'h", 48), ("Surah Al-Mulk (1-30)", 67), ("Al-Mulk", 67), ("الملك", 67),
        ("Surah Al-Kahf (سورة الكهف)", 18), ("Al Kahf | Mahmoud Khalil Al-Hussary", 18), ("108", 108),
        ("Surah Iqra", 96), ("سورة اقرأ", 96), ("Surah Al-Malaika", 35), ("Surah Ash-Sharah", 94), ("Surah Al-Kaf", 18),
        ("Surah - Al-Mulk", 67), ("Al-Mulk Surah", 67), ("067 - Surah", 67),
    ] as [(String, Int)])
    func readsTheSurahFromTheTitle(title: String, surah: Int) throws {
        let length = try length(Self.husary, surah)
        #expect(kind(title, "Mahmoud Khalil Al-Hussary", length) == .recitation(reciter: Self.husary, surah: surah))
    }

    @Test(arguments: [
        ("Surah Al-Baqarah, Part 1", 1), ("Surah Al-Baqarah (1-5)", 1), ("001 - Al-Baqarah 1-5", 1),
        ("001 Al-Baqarah first page", 1), ("001 Part 1", 1), ("Surah An-Nisa 1-10", 114), ("An-Nisa part 2", 114),
        ("Sourate An-Nissâ' (verset 3)", 114), ("Surah Al-Fateh, ayah 1-3", 1), ("Juz 30", 78), ("Juz Amma", 78),
        ("سورة البقرة من الآية ١ إلى ٥", 1), ("Surah Al-Mulk (Live)", 67), ("Surah Al-Mulk, Tarawih 2019", 67),
        ("سورة الملك - صلاة التراويح", 67), ("Surah Al-Mulk (Warsh)", 67), ("سورة الملك برواية ورش", 67),
        ("Surah Al-Mulk with English translation", 67), ("Ayatul Kursi", 2), ("Allah", 87),
        ("Surah Al-Mulk - Saud Al-Shuraim", 67), ("Al-Falaq & An-Nas 2", 114),
        ("Surah Kaf", 50), ("Surah Kaf", 18), ("Surah Al-Kaf", 50), ("Surah Al-Melaika", 67), ("Surah Sharah", 42),
        ("113 - Surah An-Nasr", 110), ("Surah 113 An-Nasr", 110), ("Sourate 113 : An-Nasr", 110),
        ("Al-Falaq Surah An-Nasr", 110), ("099 Names of Allah", 99), ("100 Duas", 100), ("001 Adhkar", 1),
        ("001 - Morning adhkar", 1), ("Tafsir Surah Al-Mulk", 67), ("تفسير سورة الملك", 67), ("Surah Al-Mulk + Dua", 67),
        ("سورة الملك مع دعاء", 67), ("Surah Al-Mulk and Adhan", 67), ("سورة الملك والأذان - أذان الفجر", 67),
        ("Surah Al-Mulk (Mujawwad)", 67), ("سورة الملك مجود", 67), ("Surah Al-Mulk - Al-Muallim", 67),
        ("سورة الملك - المصحف المعلم", 67), ("Surah Al-Mulk with kids", 67), ("سورة الملك مع الأطفال", 67),
    ] as [(String, Int)])
    func doubtIsUnknown(title: String, surahOfThatLength: Int) throws {
        let length = try length(Self.husary, surahOfThatLength)
        #expect(kind(title, "Mahmoud Khalil Al-Hussary", length) == .unknownRecitation)
    }

    @Test(arguments: [
        ("Sure", "A Band"), ("Not So Sure", "A Band"), ("Sure Thing", "A Singer"), ("Make Sure 100", "A Band"),
        ("Luqman", "A Singer"), ("يوسف", "مطرب"), ("نور", "مطربة"), ("Muhammad", "A Singer"),
        ("505", "A Band"), ("007", "A Band"), ("100 Years", "A Singer"), ("Yusuf Islam Tribute", "A Singer"),
        ("Insurance", "A Band"), ("Pressure", "A Band"), ("", ""),
        ("بليلة", "مطرب"), ("بليلة قمر", "مطرب"), ("الكرسي", "مطرب"), ("سور", "مطرب"), ("A Song", "Suren"),
        ("Surat Cinta", "A Singer"), ("Surat Cinta Untuk Starla", "A Singer"), ("Sura", "A Singer"),
    ])
    func songsStaySongs(title: String, artist: String) {
        #expect(kind(title, artist, 240) == .song)
    }

    @Test(arguments: [
        ("Maryam", "Unknown", "The Holy Qur'an"), ("مريم", "قارئ", "القرآن الكريم"), ("Track 3", "Unknown", "Surah Maryam"),
        ("112 - Al-Ikhlas", "Someone Else", ""), ("Al-Mulk", "Holy Quran", ""), ("Le Saint Coran", "Unknown", ""),
        ("Track 3", "Mishary Rashid Alafasy", ""), ("Surah", "", ""),
        ("Sura", "Mishary Rashid Alafasy", ""), ("Surat Al-Mulk", "Someone Else", ""), ("36. Sura", "Someone Else", ""),
        ("آية الكرسي", "قارئ", ""), ("Ayat al-Kursi", "Someone Else", ""), ("Track 3", "Unknown", "Sura Maryam"),
        ("Mishary Rashid Alafasy", "Unknown", ""),
    ])
    func otherSignsOfTheQuranAreEnough(title: String, artist: String, album: String) {
        #expect(kind(title, artist, album: album, 240) == .unknownRecitation)
    }

    @Test(arguments: [
        ("Al-Falaq Surah - Nasser Al-Qatami", "nasser-qatami/r1"),
        ("Al Falaq Surah Nasser Al Qatami", "nasser-qatami/r1"),
        ("113 Al-Falaq Surah | Nasser Al Qatami", "nasser-qatami/r1"),
        ("Al-Falaq Surah Nasser", "nasser-qatami/r1"),
        ("Al-Falaq - Nasser", "nasser-qatami/r1"),
        ("Al-Falaq Surah Saad Al Ghamdi", "saad-ghamdi/r1"),
        ("Al-Falaq Surah - Saad", "saad-ghamdi/r1"),
        ("Al-Falaq Surah Saud Al-Shuraim", "saud-shuraim/r1"),
        ("Al-Falaq Surah Mahmoud Khalil Al-Hussary", "mahmoud-husary/r1"),
        ("الفلق سورة محمد أيوب", "muhammad-ayyub/r1"),
        ("الفلق سورة - محمد", "muhammad-ayyub/r1"),
    ])
    func theRecitersNameIsNotASurah(title: String, reciter id: Reciter.ID) throws {
        let reciter = try #require(Recitations.reciters.first { $0.id == id })
        let falaq = reciter.length(ofSurah: 113)
        #expect(kind(title, reciter.name.en, falaq) == .recitation(reciter: id, surah: 113))
        for surah in [38, 47, 110] where abs(reciter.length(ofSurah: surah) - falaq) > 1 {
            #expect(kind(title, reciter.name.en, reciter.length(ofSurah: surah)) == .unknownRecitation)
        }
    }

    @Test func aSurahNamedLikeTheReciterIsStillFound() throws {
        let ayyub = "muhammad-ayyub/r1"
        let ghamdi = "saad-ghamdi/r1"
        #expect(try kind("سورة محمد", "محمد أيوب", length(ayyub, 47)) == .recitation(reciter: ayyub, surah: 47))
        #expect(try kind("سورة محمد - محمد أيوب", "محمد أيوب", length(ayyub, 47))
            == .recitation(reciter: ayyub, surah: 47))
        #expect(try kind("Surah Saad", "Saad Al-Ghamdi", length(ghamdi, 38)) == .recitation(reciter: ghamdi, surah: 38))
    }

    @Test(arguments: [
        "Mishary Rashid Alafasy", "Sheikh Mishary Alafasy", "مشارى العفاسى", "الشيخ مشاري بن راشد العفاسي",
        "Mishary Alafasy (مشاري العفاسي)", "Mishary Rashid Al-Afasy - Topic", "Someone Else, Mishary Alafasy",
        "MISHARY RASHID ALAFASY",
    ])
    func findsTheReciter(artist: String) throws {
        let length = try length(Self.alafasy, 67)
        #expect(kind("Surah Al-Mulk", artist, length) == .recitation(reciter: Self.alafasy, surah: 67))
    }

    @Test(arguments: [
        "Mishary Alafasy, Saud Al-Shuraim", "Mishary Alafasy & Al Sudais", "مشاري العفاسي، والشريم",
        "مشاري العفاسي وسعود الشريم", "Mishary Alafasy Junior", "",
    ])
    func anotherNameBesideTheReciterIsUnknown(artist: String) throws {
        let length = try length(Self.alafasy, 67)
        #expect(kind("Surah Al-Mulk", artist, length) == .unknownRecitation)
    }

    @Test func shuraimiIsNotShuraim() throws {
        let shuraim = "saud-shuraim/r1"
        let length = try length(shuraim, 67)
        #expect(kind("سورة الملك", "الشريم", length) == .recitation(reciter: shuraim, surah: 67))
        #expect(kind("سورة الملك", "الشريمي", length) == .unknownRecitation)
        #expect(kind("الملك", "الشريمي", length) == .song)
    }

    @Test func aLongerNameIsAnotherReciter() throws {
        let length = try length("ali-jaber/r1", 67)
        #expect(kind("سورة الملك", "علي جابر", length) == .recitation(reciter: "ali-jaber/r1", surah: 67))
        #expect(kind("سورة الملك", "علي جابر الفيفي", length) == .unknownRecitation)
    }

    @Test func maherAtTwoSecondsAwayIsUnknown() throws {
        let length = try length("maher-muaiqly/r1", 67)
        #expect(length == 326.1)
        #expect(kind("Surah Al-Mulk", "Maher Al Mueaqly", 324) == .unknownRecitation)
        #expect(kind("Surah Al-Mulk", "Maher Al Mueaqly", length - 0.9)
            == .recitation(reciter: "maher-muaiqly/r1", surah: 67))
    }

    @Test func everySurahIsFoundByItsOwnNames() throws {
        for (index, name) in QuranPages.surahNames.enumerated() {
            let surah = index + 1
            let length = try length(Self.husary, surah)
            for title in [name.ar, name.en, "سورة \(name.ar)", "Surah \(name.en)"] {
                #expect(kind(title, "الحصري", length) == .recitation(reciter: Self.husary, surah: surah), "\(title)")
            }
        }
    }

    @Test(arguments: [
        """
        Al-Fatihah,Al-Baqarah,Ali 'Imran,An-Nisa,Al-Ma'idah,Al-An'am,Al-A'raf,Al-Anfal,At-Tawbah,Yunus,Hud, \
        Yusuf,Ar-Ra'd,Ibrahim,Al-Hijr,An-Nahl,Al-Isra,Al-Kahf,Maryam,Taha,Al-Anbya,Al-Hajj,Al-Mu'minun, \
        An-Nur,Al-Furqan,Ash-Shu'ara,An-Naml,Al-Qasas,Al-'Ankabut,Ar-Rum,Luqman,As-Sajdah,Al-Ahzab,Saba, \
        Fatir,Ya-Sin,As-Saffat,Sad,Az-Zumar,Ghafir,Fussilat,Ash-Shuraa,Az-Zukhruf,Ad-Dukhan,Al-Jathiyah, \
        Al-Ahqaf,Muhammad,Al-Fath,Al-Hujurat,Qaf,Adh-Dhariyat,At-Tur,An-Najm,Al-Qamar,Ar-Rahman,Al-Waqi'ah, \
        Al-Hadid,Al-Mujadila,Al-Hashr,Al-Mumtahanah,As-Saf,Al-Jumu'ah,Al-Munafiqun,At-Taghabun,At-Talaq, \
        At-Tahrim,Al-Mulk,Al-Qalam,Al-Haqqah,Al-Ma'arij,Nuh,Al-Jinn,Al-Muzzammil,Al-Muddaththir,Al-Qiyamah, \
        Al-Insan,Al-Mursalat,An-Naba,An-Nazi'at,'Abasa,At-Takwir,Al-Infitar,Al-Mutaffifin,Al-Inshiqaq, \
        Al-Buruj,At-Tariq,Al-A'la,Al-Ghashiyah,Al-Fajr,Al-Balad,Ash-Shams,Al-Layl,Ad-Duhaa,Ash-Sharh,At-Tin, \
        Al-'Alaq,Al-Qadr,Al-Bayyinah,Az-Zalzalah,Al-'Adiyat,Al-Qari'ah,At-Takathur,Al-'Asr,Al-Humazah, \
        Al-Fil,Quraysh,Al-Ma'un,Al-Kawthar,Al-Kafirun,An-Nasr,Al-Masad,Al-Ikhlas,Al-Falaq,An-Nas
        """,
        """
        Al Fatiha,Al Baqara,Al Imran,An Nissa,Al Maida,Al Anam,Al Araf,Al Anfal,At Tawba,Younous,Houd, \
        Youssouf,Ar Raad,Ibrahim,Al Hijr,An Nahl,Al Isra,Al Kahf,Mariam,Ta-Ha,Al Anbiya,Al Hajj, \
        Al Mouminoune,An Nour,Al Fourqane,Ach Chouara,An Naml,Al Qassas,Al Ankabout,Ar Roum,Louqman, \
        As Sajda,Al Ahzab,Saba,Fatir,Ya Sin,As Saffat,Sad,Az Zoumar,Ghafir,Foussilat,Ach Choura, \
        Az Zoukhrouf,Ad Doukhane,Al Jathiya,Al Ahqaf,Mohamed,Al Fath,Al Houjourat,Qaf,Ad Dariyat,At Tour, \
        An Najm,Al Qamar,Ar Rahmane,Al Waqia,Al Hadid,Al Moujadala,Al Hachr,Al Moumtahana,As Saff, \
        Al Joumoua,Al Mounafiqoune,At Taghaboun,At Talaq,At Tahrim,Al Moulk,Al Qalam,Al Haqqa,Al Maarij, \
        Nouh,Al Jinn,Al Mouzzamil,Al Mouddathir,Al Qiyama,Al Insan,Al Moursalat,An Naba,An Naziat,Abassa, \
        At Takwir,Al Infitar,Al Moutaffifine,Al Inchiqaq,Al Bourouj,At Tariq,Al Ala,Al Ghachiya,Al Fajr, \
        Al Balad,Ach Chams,Al Layl,Ad Douha,Ach Charh,At Tine,Al Alaq,Al Qadr,Al Bayyina,Az Zalzala, \
        Al Adiyat,Al Qaria,At Takathour,Al Asr,Al Houmaza,Al Fil,Qouraych,Al Maoun,Al Kawthar,Al Kafiroune, \
        An Nasr,Al Masad,Al Ikhlas,Al Falaq,An Nas
        """,
    ])
    func usualSpellingsNeverGiveAnotherSurah(names: String) throws {
        let names = names.split(separator: ",").map(String.init)
        #expect(names.count == 114)
        let husary = try #require(Recitations.reciters.first { $0.id == Self.husary })
        let matcher = RecitationMatcher(reciters: [husary])
        for (index, name) in names.enumerated() {
            let own = husary.length(ofSurah: index + 1)
            for surah in 1...114 where surah == index + 1 || abs(husary.length(ofSurah: surah) - own) > 1 {
                let track = TrackInfo(
                    title: "Surah \(name)", artist: "Al Husary", album: "", length: husary.length(ofSurah: surah)
                )
                let expected: TrackKind = surah == index + 1
                    ? .recitation(reciter: husary.id, surah: surah) : .unknownRecitation
                #expect(matcher.kind(of: track) == expected, "\(name) at the length of \(surah)")
            }
        }
    }

    @Test func everyAliasFindsItsReciter() {
        for reciter in Recitations.reciters {
            for alias in reciter.aliases {
                #expect(kind("Surah Al-Baqarah", alias, reciter.length(ofSurah: 2))
                    == .recitation(reciter: reciter.id, surah: 2), "\(alias)")
            }
        }
    }

    @Test func aTitleThatFitsTwoSurahsIsUnknown() throws {
        var lengths = Array(repeating: 9_000_000, count: 114)
        lengths[112] = 20_000
        lengths[113] = 20_500
        func kind(_ lengths: [Int]) throws -> TrackKind {
            let reciter = Reciter(
                id: "a/r1", name: LocalizedPair(ar: "قارئ", en: "A Reciter"), aliases: ["A Reciter"],
                audio: try #require(URL(string: "https://example.org/")), lengths: lengths, withoutVerses: []
            )
            return RecitationMatcher(reciters: [reciter])
                .kind(of: TrackInfo(title: "Al-Falaq, An-Nas", artist: "A Reciter", album: "", length: 20))
        }
        #expect(try kind(lengths) == .unknownRecitation)
        lengths[113] = 30_000
        #expect(try kind(lengths) == .recitation(reciter: "a/r1", surah: 113))
    }
}
