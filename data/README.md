# بيانات اختيارية يُنزّلها التطبيق عند الطلب

تُنزَّل من صفحة المصحف في تطبيق «القرآن حول العالم» حين يختارها القارئ، وتُحفظ على جهازه.
يُعاد جلب الترجمات وفحص إصداراتها بسير العمل `data-sources.yml` قبل كل تحديث للتطبيق.

| الملف | المصدر | الإصدار / آخر تحديث | الترخيص |
|---|---|---|---|
| tafsir-ibn_kathir / tabari / baghawi / qurtubi | المكتبة القرآنية الشاملة QUL ‏(qul.tarteel.ai) عبر مشروع Tafsir API | — | نصوص تراثية؛ مع نسبة المصدر |
| tafsir-jalalayn | riotu-lab/Quran-Tafseers | — | Apache-2.0 |
| tr-en_saheeh (مدمج) | Tanzil en.sahih — Saheeh International | Last Update: April 24, 2011 | غير تجاري، مع ذكر المصدر ورابط tanzil.net/trans، دون تعديل |
| tr-en_hilali_khan | Tanzil en.hilali — al-Hilali & Muhsin Khan | Last Update: December 13, 2010 | كذلك |
| tr-ur_junagarhi | Tanzil ur.junagarhi — Muhammad Junagarhi | Last Update: April 25, 2011 | كذلك |
| tr-tr_diyanet | Tanzil tr.diyanet — Diyanet İşleri | Last Update: December 27, 2011 | كذلك |
| tr-ru_kuliev | Tanzil ru.kuliev — Elmir Kuliev | Last Update: May 29, 2011 | كذلك |
| tr-fr_rashid | QuranEnc french_rashid — French Translation - Rachid Maach | v1.0.4 | بإذن IslamHouse؛ «Source: QuranEnc.com» واسم الترجمة وإصدارها، دون تعديل |
| tr-id_complex | QuranEnc indonesian_complex — Indonesian Translation - The Complex | v1.0.1 | كذلك |
| tr-tr_shaban | QuranEnc turkish_shaban — Turkish Translation - Shaaban British | v1.1.0 | كذلك |
| tr-es_montada | QuranEnc spanish_montada_eu — Spanish Translation - Noor International Center | v1.0.1 | كذلك |
| tr-bn_rwwad | QuranEnc bengali_rwwad — Bengali Translation - Rowwad Translation Center | v1.1.4 | كذلك |

نصوص الترجمات منقولة حرفيًا من المصدر (مع حواشي QuranEnc كما هي). الحقل `rev` في كل ملف: إن تغيّر أعاد التطبيق تنزيل الملف عند القارئ.

تفسير ابن كثير: نُقل تفسير الآية ٧ من الفاتحة الذي كان في بداية ٢:١ في ملف المصدر إلى موضعه.
