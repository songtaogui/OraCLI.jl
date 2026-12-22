
"""
    V_bioidx_fa()

FASTA index check: `.fai` append-style.
"""
function V_bioidx_fa()
    return ValidatorSpec(
        "V_bioidx_fa",
        "FASTA index file (.fai) must exist",
        validator_fn(V_file_has_index(; suffixes=[".fai"], mode=:all)),
    )
end

"""
    V_bioidx_gvcf()

gVCF/VCF tabix index check: `.tbi` or `.csi`.
"""
function V_bioidx_gvcf()
    return ValidatorSpec(
        "V_bioidx_gvcf",
        "gVCF index file (.tbi or .csi) must exist",
        validator_fn(V_file_has_index(; suffixes=[".tbi", ".csi"], mode=:any)),
    )
end

"""
    V_bioidx_xam()

BAM/CRAM/SAM common index check: `.bai` or `.csi`.
"""
function V_bioidx_xam()
    return ValidatorSpec(
        "V_bioidx_xam",
        "Alignment index file (.bai or .csi) must exist",
        validator_fn(V_file_has_index(; suffixes=[".bai", ".csi"], mode=:any)),
    )
end

"""
    V_bioidx_csi()

Generic `.csi` index check.
"""
function V_bioidx_csi()
    return ValidatorSpec(
        "V_bioidx_csi",
        "CSI index file (.csi) must exist",
        validator_fn(V_file_has_index(; suffixes=[".csi"], mode=:all)),
    )
end

"""
    V_bioidx_blastdb()

BLAST database index check (common extensions, replacement-style from base name).
"""
function V_bioidx_blastdb()
    exts = [".pin", ".phr", ".psq", ".nin", ".nhr", ".nsq"]
    return ValidatorSpec(
        "V_bioidx_blastdb",
        "BLAST database index files must exist",
        validator_fn(V_file_has_index(; replace_ext=exts, mode=:any, strip_all_ext=true)),
    )
end

"""
    V_bioidx_hisat2()

HISAT2 index check (`.1.ht2` ... `.8.ht2`, old style).
"""
function V_bioidx_hisat2()
    exts = [".1.ht2", ".2.ht2", ".3.ht2", ".4.ht2", ".5.ht2", ".6.ht2", ".7.ht2", ".8.ht2"]
    return ValidatorSpec(
        "V_bioidx_hisat2",
        "HISAT2 index files must all exist",
        validator_fn(V_file_has_index(; replace_ext=exts, mode=:all, strip_all_ext=true)),
    )
end

"""
    V_bioidx_star()

STAR index directory marker check.
This validator expects input path to be STAR genomeDir and checks key files.
"""
function V_bioidx_star()
    needed = ["Genome", "SA", "SAindex"]
    return ValidatorSpec(
        "V_bioidx_star",
        "STAR index directory must contain Genome, SA, and SAindex",
        x -> begin
            d = String(x)
            isdir(d) || return false
            all(f -> isfile(joinpath(d, f)), needed)
        end,
    )
end

"""
    V_bioidx_diamond()

DIAMOND index check (`.dmnd` replacement-style).
"""
function V_bioidx_diamond()
    return ValidatorSpec(
        "V_bioidx_diamond",
        "DIAMOND index file (.dmnd) must exist",
        validator_fn(
            V_file_has_index(; replace_ext=[".dmnd"], mode=:all, strip_all_ext=true)
        ),
    )
end

"""
    V_bioidx_bowtie2()

Bowtie2 index check (`.1.bt2`...`.4.bt2` and `.rev.1.bt2`, `.rev.2.bt2`).
"""
function V_bioidx_bowtie2()
    exts = [".1.bt2", ".2.bt2", ".3.bt2", ".4.bt2", ".rev.1.bt2", ".rev.2.bt2"]
    return ValidatorSpec(
        "V_bioidx_bowtie2",
        "Bowtie2 index files must all exist",
        validator_fn(V_file_has_index(; replace_ext=exts, mode=:all, strip_all_ext=true)),
    )
end

"""
    V_bioidx_bwa()

BWA index check (`.amb`, `.ann`, `.bwt`, `.pac`, `.sa`) append-style.
"""
function V_bioidx_bwa()
    return ValidatorSpec(
        "V_bioidx_bwa",
        "BWA index files (.amb, .ann, .bwt, .pac, .sa) must all exist",
        validator_fn(
            V_file_has_index(; suffixes=[".amb", ".ann", ".bwt", ".pac", ".sa"], mode=:all)
        ),
    )
end

"""
    V_bioidx_salmon()

Salmon index directory check (expects directory with `hash.bin` and `versionInfo.json`).
"""
function V_bioidx_salmon()
    return ValidatorSpec(
        "V_bioidx_salmon",
        "Salmon index directory must contain hash.bin and versionInfo.json",
        x -> begin
            d = String(x)
            isdir(d) || return false
            isfile(joinpath(d, "hash.bin")) && isfile(joinpath(d, "versionInfo.json"))
        end,
    )
end

"""
    V_bioidx_kallisto()

Kallisto index check (`.idx` replacement-style).
"""
function V_bioidx_kallisto()
    return ValidatorSpec(
        "V_bioidx_kallisto",
        "Kallisto index file (.idx) must exist",
        validator_fn(
            V_file_has_index(; replace_ext=[".idx"], mode=:all, strip_all_ext=true)
        ),
    )
end
