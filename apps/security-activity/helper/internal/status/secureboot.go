package status

import (
	"bytes"
	"crypto/x509"
	"encoding/binary"
	"errors"
	"fmt"
	"os"
	"strings"
)

// SecureBoot is the firmware's boot verification and who it trusts.
type SecureBoot struct {
	Level string `json:"level"`
	// State: on, off, setup_mode (keys can be replaced by anyone with the
	// machine), not_uefi, unknown.
	State string `json:"state"`
	// Trust: who the firmware's signature database trusts.
	//   microsoft  boot software signed by Microsoft's UEFI CA (most PCs;
	//              Basalt OS boots through Fedora's shim, signed by it)
	//   basalt     only Basalt-signed boot software (custom db mode)
	//   custom     other keys of the owner, no Microsoft
	//   none       the database is empty
	Trust string `json:"trust,omitempty"`
	// Certificate names in the platform key, key exchange keys and the
	// signature database (common name, else organization).
	PK  []string `json:"pk,omitempty"`
	KEK []string `json:"kek,omitempty"`
	DB  []string `json:"db,omitempty"`
	// Machine owner keys enrolled through shim (MokListRT).
	MOKs []string `json:"moks,omitempty"`
	// Whether the Basalt kernel module CA is among the MOKs; absent when
	// this build ships no CA.
	BasaltCAEnrolled *bool `json:"basalt_ca_enrolled,omitempty"`
	// Kernel lockdown (none, integrity, confidentiality) and module
	// signature enforcement.
	Lockdown         string `json:"lockdown,omitempty"`
	ModulesSigned    *bool  `json:"modules_signed,omitempty"`
	MicrosoftInDB    bool   `json:"microsoft_in_db"`
	BasaltInDB       bool   `json:"basalt_in_db"`
	OwnPlatformKey   bool   `json:"own_platform_key"`
	PlatformKeyOwner string `json:"platform_key_owner,omitempty"`
}

const (
	efiGlobalGUID   = "8be4df61-93ca-11d2-aa0d-00e098032b8c"
	efiImageSecGUID = "d719b2cb-3d3a-4596-a3bc-dad00e67656f"
	shimLockGUID    = "605dab50-e046-4300-abb6-3dd810dd8b23"
)

// EFI_CERT_X509_GUID a5c059a1-94e4-4aa7-87b5-ab155c2bf072, in the
// on-disk (mixed endian) byte order.
var certX509GUID = []byte{0xa1, 0x59, 0xc0, 0xa5, 0xe4, 0x94, 0xa7, 0x4a, 0x87, 0xb5, 0xab, 0x15, 0x5c, 0x2b, 0xf0, 0x72}

func (c *Collector) secureBoot(fail func(string, error)) SecureBoot {
	var s SecureBoot
	if _, err := os.Stat(c.p(pathEFI)); err != nil {
		s.State, s.Level = "not_uefi", LevelAttention
		return s
	}
	sb, err := c.efiVar("SecureBoot", efiGlobalGUID)
	if err != nil || len(sb) < 1 {
		if err == nil {
			err = errors.New("SecureBoot variable is empty")
		}
		fail("secure_boot", err)
		s.State, s.Level = "unknown", LevelUnknown
		return s
	}
	setup, _ := c.efiVar("SetupMode", efiGlobalGUID)
	switch {
	case len(setup) > 0 && setup[0] == 1:
		s.State = "setup_mode"
	case sb[0] == 1:
		s.State = "on"
	default:
		s.State = "off"
	}
	pk := c.certs("PK", efiGlobalGUID)
	kek := c.certs("KEK", efiGlobalGUID)
	db := c.certs("db", efiImageSecGUID)
	s.PK, s.KEK, s.DB = names(pk), names(kek), names(db)
	for _, cert := range db {
		if isMicrosoft(cert) {
			s.MicrosoftInDB = true
		}
		if isBasalt(cert) {
			s.BasaltInDB = true
		}
	}
	if len(pk) > 0 {
		s.PlatformKeyOwner = orgOrName(pk[0])
		s.OwnPlatformKey = isBasalt(pk[0])
	}
	switch {
	case len(db) == 0:
		s.Trust = "none"
	case s.MicrosoftInDB:
		s.Trust = "microsoft"
	case s.BasaltInDB:
		s.Trust = "basalt"
	default:
		s.Trust = "custom"
	}
	// shim mirrors its MOK list to a runtime variable; newer kernels also
	// expose it under mok-variables (without the attribute header).
	moks := c.certs("MokListRT", shimLockGUID)
	if len(moks) == 0 {
		if b, err := os.ReadFile(c.p(pathMokVars + "/MokListRT")); err == nil {
			moks = parseSigLists(b)
		}
	}
	s.MOKs = names(moks)
	if ca, err := os.ReadFile(c.p(pathBasaltCA)); err == nil && len(ca) > 0 && ca[0] == 0x30 {
		enrolled := false
		for _, m := range moks {
			enrolled = enrolled || bytes.Equal(m.Raw, ca)
		}
		s.BasaltCAEnrolled = &enrolled
	}
	if v, err := readTrim(c.p(pathLockdown)); err == nil {
		// "none [integrity] confidentiality": the bracketed one is active.
		if i, j := strings.Index(v, "["), strings.Index(v, "]"); i >= 0 && j > i {
			s.Lockdown = v[i+1 : j]
		}
	}
	if v, err := readTrim(c.p(pathSigEnforce)); err == nil {
		on := v == "Y" || v == "1"
		s.ModulesSigned = &on
	}
	switch s.State {
	case "on":
		s.Level = LevelGood
	default:
		s.Level = LevelProblem
	}
	return s
}

// efiVar reads an EFI variable's data (efivarfs puts a 4-byte attribute
// word in front).
func (c *Collector) efiVar(name, guid string) ([]byte, error) {
	b, err := os.ReadFile(c.p(pathEFIVars + "/" + name + "-" + guid))
	if err != nil {
		return nil, err
	}
	if len(b) < 4 {
		return nil, fmt.Errorf("%s: short variable", name)
	}
	return b[4:], nil
}

func (c *Collector) certs(name, guid string) []*x509.Certificate {
	b, err := c.efiVar(name, guid)
	if err != nil {
		return nil
	}
	return parseSigLists(b)
}

// parseSigLists reads EFI_SIGNATURE_LIST structures and returns the X.509
// certificates in them (hashes and other entry types are skipped).
func parseSigLists(b []byte) []*x509.Certificate {
	var out []*x509.Certificate
	for len(b) >= 28 {
		listSize := binary.LittleEndian.Uint32(b[16:20])
		hdrSize := binary.LittleEndian.Uint32(b[20:24])
		sigSize := binary.LittleEndian.Uint32(b[24:28])
		if listSize < 28 || int(listSize) > len(b) || sigSize <= 16 || 28+hdrSize > listSize {
			break
		}
		list := b[:listSize]
		if bytes.Equal(list[:16], certX509GUID) {
			body := list[28+hdrSize:]
			for len(body) >= int(sigSize) {
				// Each entry: owner GUID (16 bytes), then the DER certificate.
				if cert, err := x509.ParseCertificate(body[16:sigSize]); err == nil {
					out = append(out, cert)
				}
				body = body[sigSize:]
			}
		}
		b = b[listSize:]
	}
	return out
}

func names(certs []*x509.Certificate) []string {
	out := make([]string, 0, len(certs))
	for _, c := range certs {
		out = append(out, certName(c))
	}
	if len(out) == 0 {
		return nil
	}
	return out
}

func certName(c *x509.Certificate) string {
	if c.Subject.CommonName != "" {
		return c.Subject.CommonName
	}
	return orgOrName(c)
}

func orgOrName(c *x509.Certificate) string {
	if len(c.Subject.Organization) > 0 {
		return c.Subject.Organization[0]
	}
	return c.Subject.CommonName
}

func isMicrosoft(c *x509.Certificate) bool {
	for _, o := range c.Subject.Organization {
		if strings.Contains(o, "Microsoft") {
			return true
		}
	}
	return strings.Contains(c.Subject.CommonName, "Microsoft")
}

func isBasalt(c *x509.Certificate) bool {
	s := strings.ToLower(c.Subject.CommonName + " " + strings.Join(c.Subject.Organization, " "))
	return strings.Contains(s, "basalt")
}
