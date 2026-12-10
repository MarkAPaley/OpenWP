unit RecoveryRecord;

{ A recovery record: extra data stored with a file that can rebuild parts of
  it that were damaged later (a bad sector, a scratched or magnetised disk).

  The protected bytes are cut into K blocks of equal size (the last one padded
  with zeros) and M parity blocks are worked out from them with a
  Reed-Solomon erasure code over GF(2^8): parity block j, byte b, is the sum
  over the data blocks i of C[j,i] * data[i,b], with C the Cauchy matrix
  C[j,i] = 1 / (x_j + y_i), y_i = i, x_j = K + j.  Every square part of a
  Cauchy matrix can be inverted, so any M blocks that went bad can be worked
  out again from the others.  Each block's CRC-32 is stored, which tells
  which blocks are bad; damage spread over at most M blocks (data or parity)
  can be repaired.  K is at most MaxDataBlocks, and M is about a tenth of K,
  but at least enough to rebuild one lost 4 KB disk sector, so the record
  costs roughly 10% of the protected size, and about 4.5 KB for a small
  file.

  Layout of a record, all numbers little-endian:
    header   magic "OWPRECV1", protected length (8 bytes), block size (4),
             K (2), M (2), the CRC-32 of each data block and then of each
             parity block (4 each), and the CRC-32 of the header so far (4)
    parity   M blocks
    header   the same header again, so that one copy may be damaged
  The record does not say where the protected bytes are; the caller knows
  (for a package, they are the start of the file). }

{$I defines.inc}

interface

uses
  SysUtils;

const
  RecoveryMagic: array[0..7] of AnsiChar = 'OWPRECV1';
  MaxDataBlocks = 200;
  MinBlockSize = 512;

type
  TRepairResult = (
    rrIntact,       { every block's checksum is right }
    rrRepaired,     { some blocks were bad and have been rebuilt }
    rrTooDamaged    { more blocks are bad than the parity can rebuild }
  );

  TRecoveryInfo = record
    Valid: Boolean;
    ProtectedLength: Int64;
    BlockSize, DataBlocks, ParityBlocks: Integer;
    BadBlocks: Integer;     { filled in by RepairData }
  end;

{ The recovery record for ALength bytes at AData. }
function BuildRecoveryRecord(const AData; ALength: Int64): TBytes;

{ Looks for a record whose header is intact in AFile (searching from the end)
  and returns its parameters and where its parity blocks start.  False when
  there is none. }
function FindRecoveryRecord(const AFile: TBytes; out AInfo: TRecoveryInfo;
  out AParityOffset: Int64; out ACrcs: TBytes): Boolean;

{ Checks the protected bytes at the start of AFile against a record found by
  FindRecoveryRecord and rebuilds bad blocks in place.  AInfo.BadBlocks tells
  how many data blocks were bad. }
function RepairData(var AFile: TBytes; var AInfo: TRecoveryInfo;
  AParityOffset: Int64; const ACrcs: TBytes): TRepairResult;

{ CRC-32 (the ZIP one) of ALength bytes. }
function Crc32Of(const AData; ALength: Int64): Cardinal;

implementation

{ ---- CRC-32 ---- }

var
  CrcTable: array[0..255] of Cardinal;

function Crc32Of(const AData; ALength: Int64): Cardinal;
var
  P: PByte;
  Remaining: Int64;
begin
  Result := $FFFFFFFF;
  P := @AData;
  Remaining := ALength;
  { Int64 is not an ordinal on 32-bit targets, so no for-loop here }
  while Remaining > 0 do
  begin
    Result := CrcTable[(Result xor P^) and $FF] xor (Result shr 8);
    Inc(P);
    Dec(Remaining);
  end;
  Result := Result xor $FFFFFFFF;
end;

procedure MakeCrcTable;
var
  N, K: Integer;
  C: Cardinal;
begin
  for N := 0 to 255 do
  begin
    C := Cardinal(N);
    for K := 0 to 7 do
      if (C and 1) <> 0 then
        C := $EDB88320 xor (C shr 1)
      else
        C := C shr 1;
    CrcTable[N] := C;
  end;
end;

{ ---- GF(2^8), polynomial x^8 + x^4 + x^3 + x^2 + 1 ---- }

var
  GfExp: array[0..511] of Byte;
  GfLog: array[0..255] of Integer;

{ ---- parameters and header ---- }

procedure ChooseSizes(ALength: Int64; out ABlock, AK, AM: Integer);
const
  SectorSize = 4096;
var
  B: Int64;
  SectorBlocks, Small: Integer;
begin
  B := (ALength + MaxDataBlocks - 1) div MaxDataBlocks;
  B := ((B + MinBlockSize - 1) div MinBlockSize) * MinBlockSize;
  if B < MinBlockSize then
    B := MinBlockSize;
  ABlock := Integer(B);
  AK := Integer((ALength + B - 1) div B);
  if AK < 1 then
    AK := 1;
  { About a tenth, but always enough to rebuild a lost 4 KB disk sector
  (which spoils 4096 / ABlock + 1 blocks), unless the file is so small that
  it would all be in one sector anyway. }
  AM := (AK + 9) div 10;
  SectorBlocks := SectorSize div ABlock + 1;
  if AK < SectorBlocks then
    Small := AK
  else
    Small := SectorBlocks;
  if Small < 2 then
    Small := 2;
  if AM < Small then
    AM := Small;
end;

function GfInv(A: Byte): Byte; inline;
begin
  Result := GfExp[255 - GfLog[A]];
end;

function Cauchy(AParity, AData, AK: Integer): Byte; inline;
begin
  Result := GfInv(Byte((AK + AParity) xor AData));
end;

function GfMul(A, B: Byte): Byte; inline;
begin
  if (A = 0) or (B = 0) then
    Result := 0
  else
    Result := GfExp[GfLog[A] + GfLog[B]];
end;

procedure MakeGfTables;
var
  I, X: Integer;
begin
  X := 1;
  for I := 0 to 254 do
  begin
    GfExp[I] := X;
    GfLog[X] := I;
    X := X shl 1;
    if X >= 256 then
      X := X xor $11D;
  end;
  for I := 255 to 511 do
    GfExp[I] := GfExp[I - 255];
  GfLog[0] := 0;   { never used: zero has no logarithm }
end;

{ Dst[b] := Dst[b] xor C * Src[b] for ACount bytes. }
procedure MulAdd(Dst, Src: PByte; C: Byte; ACount: Integer);
var
  T: array[0..255] of Byte;
  I: Integer;
begin
  if C = 0 then
    Exit;
  for I := 0 to 255 do
    T[I] := GfMul(Byte(I), C);
  for I := 0 to ACount - 1 do
    Dst[I] := Dst[I] xor T[Src[I]];
end;

const
  FixedHeader = 8 + 8 + 4 + 2 + 2;

{ Block I of the protected data, padded with zeros, copied to ADst. }
procedure CopyBlock(const AData: PByte; ALength: Int64; ABlock, AIndex: Integer; ADst: PByte);
var
  Start, N: Int64;
begin
  FillChar(ADst^, ABlock, 0);
  Start := Int64(AIndex) * ABlock;
  N := ALength - Start;
  if N > ABlock then
    N := ABlock;
  if N > 0 then
    Move(AData[Start], ADst^, N);
end;

function GetU16(const B: TBytes; AAt: Int64): Integer;
begin
  Result := B[AAt] or (B[AAt + 1] shl 8);
end;

function GetU32(const B: TBytes; AAt: Int64): Cardinal;
begin
  Result := Cardinal(B[AAt]) or (Cardinal(B[AAt + 1]) shl 8) or
    (Cardinal(B[AAt + 2]) shl 16) or (Cardinal(B[AAt + 3]) shl 24);
end;

{ How many of the parity blocks at AOffset match their checksums; -1 when
  they would not fit in the file. }
function GoodParityAt(const AFile: TBytes; const AInfo: TRecoveryInfo;
  AOffset: Int64; const ACrcs: TBytes): Integer;
var
  J: Integer;
begin
  if (AOffset < 0) or (AOffset + Int64(AInfo.ParityBlocks) * AInfo.BlockSize > Length(AFile)) then
    Exit(-1);
  Result := 0;
  for J := 0 to AInfo.ParityBlocks - 1 do
    if Crc32Of(AFile[AOffset + Int64(J) * AInfo.BlockSize], AInfo.BlockSize) =
      GetU32(ACrcs, 4 * (Int64(AInfo.DataBlocks) + J)) then
      Inc(Result);
end;

function HeaderSize(AK, AM: Integer): Integer;
begin
  Result := FixedHeader + 4 * (AK + AM) + 4;
end;

{ The header at AAt, when it is intact: its sizes and checksums. }
function HeaderAt(const AFile: TBytes; AAt: Int64; out AInfo: TRecoveryInfo;
  out ACrcs: TBytes): Boolean;
var
  H, I: Integer;
  L: Int64;
begin
  Result := False;
  AInfo.Valid := False;
  ACrcs := nil;
  if AAt + FixedHeader > Length(AFile) then
    Exit;
  if not CompareMem(@AFile[AAt], @RecoveryMagic[0], 8) then
    Exit;
  L := 0;
  for I := 7 downto 0 do
    L := (L shl 8) or AFile[AAt + 8 + I];
  AInfo.ProtectedLength := L;
  AInfo.BlockSize := Integer(GetU32(AFile, AAt + 16));
  AInfo.DataBlocks := GetU16(AFile, AAt + 20);
  AInfo.ParityBlocks := GetU16(AFile, AAt + 22);
  AInfo.BadBlocks := 0;
  if (AInfo.BlockSize < 1) or (AInfo.DataBlocks < 1) or (AInfo.ParityBlocks < 1) or
    (AInfo.DataBlocks + AInfo.ParityBlocks > 256) or (L < 0) or
    (L > Int64(AInfo.DataBlocks) * AInfo.BlockSize) then
    Exit;
  H := HeaderSize(AInfo.DataBlocks, AInfo.ParityBlocks);
  if AAt + H > Length(AFile) then
    Exit;
  if Crc32Of(AFile[AAt], Int64(H) - 4) <> GetU32(AFile, AAt + H - 4) then
    Exit;
  SetLength(ACrcs, 4 * (AInfo.DataBlocks + AInfo.ParityBlocks));
  Move(AFile[AAt + FixedHeader], ACrcs[0], Length(ACrcs));
  AInfo.Valid := True;
  Result := True;
end;

function FindRecoveryRecord(const AFile: TBytes; out AInfo: TRecoveryInfo;
  out AParityOffset: Int64; out ACrcs: TBytes): Boolean;
var
  At, Span: Int64;
  H, After, Before: Integer;
begin
  Result := False;
  AParityOffset := -1;
  At := Int64(Length(AFile)) - 8;
  while At >= 0 do
  begin
    if (AFile[At] = Ord('O')) and CompareMem(@AFile[At], @RecoveryMagic[0], 8) and
      HeaderAt(AFile, At, AInfo, ACrcs) then
    begin
      { The first copy is followed by the parity, the second preceded by it:
        take whichever place has more intact parity blocks. }
      H := HeaderSize(AInfo.DataBlocks, AInfo.ParityBlocks);
      Span := Int64(AInfo.ParityBlocks) * AInfo.BlockSize;
      After := GoodParityAt(AFile, AInfo, At + H, ACrcs);
      Before := GoodParityAt(AFile, AInfo, At - Span, ACrcs);
      if (After >= 0) and (After >= Before) then
        AParityOffset := At + H
      else if Before >= 0 then
        AParityOffset := At - Span;
      if AParityOffset >= 0 then
        Exit(True);
    end;
    Dec(At);
  end;
  AInfo.Valid := False;
end;

{ Inverts the N x N matrix A over GF(2^8) in place (Gauss-Jordan).  False if
  it cannot be inverted, which a Cauchy matrix never is. }
function Invert(var A: array of Byte; N: Integer): Boolean;
var
  Inv: array of Byte;
  R, C, P, K: Integer;
  F, T: Byte;
begin
  Inv := nil;
  SetLength(Inv, N * N);
  for R := 0 to N - 1 do
    for C := 0 to N - 1 do
      if R = C then Inv[R * N + C] := 1 else Inv[R * N + C] := 0;
  for C := 0 to N - 1 do
  begin
    P := C;
    while (P < N) and (A[P * N + C] = 0) do
      Inc(P);
    if P = N then
      Exit(False);
    if P <> C then
      for K := 0 to N - 1 do
      begin
        T := A[P * N + K]; A[P * N + K] := A[C * N + K]; A[C * N + K] := T;
        T := Inv[P * N + K]; Inv[P * N + K] := Inv[C * N + K]; Inv[C * N + K] := T;
      end;
    F := GfInv(A[C * N + C]);
    for K := 0 to N - 1 do
    begin
      A[C * N + K] := GfMul(A[C * N + K], F);
      Inv[C * N + K] := GfMul(Inv[C * N + K], F);
    end;
    for R := 0 to N - 1 do
      if (R <> C) and (A[R * N + C] <> 0) then
      begin
        F := A[R * N + C];
        for K := 0 to N - 1 do
        begin
          A[R * N + K] := A[R * N + K] xor GfMul(F, A[C * N + K]);
          Inv[R * N + K] := Inv[R * N + K] xor GfMul(F, Inv[C * N + K]);
        end;
      end;
  end;
  for K := 0 to N * N - 1 do
    A[K] := Inv[K];
  Result := True;
end;

procedure PutU16(var B: TBytes; AAt: Integer; V: Integer);
begin
  B[AAt] := V and $FF;
  B[AAt + 1] := (V shr 8) and $FF;
end;

procedure PutU32(var B: TBytes; AAt: Integer; V: Cardinal);
begin
  B[AAt] := V and $FF;
  B[AAt + 1] := (V shr 8) and $FF;
  B[AAt + 2] := (V shr 16) and $FF;
  B[AAt + 3] := (V shr 24) and $FF;
end;

function BuildRecoveryRecord(const AData; ALength: Int64): TBytes;
var
  Block, K, M, H, I, J: Integer;
  Data: PByte;
  Buf: TBytes;
  Parity: PByte;
  L: Int64;
begin
  Data := @AData;
  ChooseSizes(ALength, Block, K, M);
  H := HeaderSize(K, M);
  Result := nil;
  SetLength(Result, 2 * Int64(H) + Int64(M) * Block);
  FillChar(Result[0], Length(Result), 0);
  Parity := @Result[H];
  Buf := nil;
  SetLength(Buf, Block);
  Move(RecoveryMagic[0], Result[0], 8);
  L := ALength;
  for I := 0 to 7 do
  begin
    Result[8 + I] := L and $FF;
    L := L shr 8;
  end;
  PutU32(Result, 16, Cardinal(Block));
  PutU16(Result, 20, K);
  PutU16(Result, 22, M);
  for I := 0 to K - 1 do
  begin
    CopyBlock(Data, ALength, Block, I, @Buf[0]);
    PutU32(Result, FixedHeader + 4 * I, Crc32Of(Buf[0], Block));
    for J := 0 to M - 1 do
      MulAdd(@Parity[Int64(J) * Block], @Buf[0], Cauchy(J, I, K), Block);
  end;
  for J := 0 to M - 1 do
    PutU32(Result, FixedHeader + 4 * (K + J), Crc32Of(Parity[Int64(J) * Block], Block));
  PutU32(Result, Int64(H) - 4, Crc32Of(Result[0], Int64(H) - 4));
  Move(Result[0], Result[H + Int64(M) * Block], H);
end;

function RepairData(var AFile: TBytes; var AInfo: TRecoveryInfo;
  AParityOffset: Int64; const ACrcs: TBytes): TRepairResult;
var
  K, M, Block, I, J, R, C, E: Integer;
  Len: Int64;
  Bad, GoodParity: array of Integer;
  IsBad: array of Boolean;
  Buf: TBytes;
  Syn: array of TBytes;
  A: array of Byte;
  Fixed: TBytes;
  Start, N: Int64;
begin
  K := AInfo.DataBlocks;
  M := AInfo.ParityBlocks;
  Block := AInfo.BlockSize;
  Len := AInfo.ProtectedLength;
  AInfo.BadBlocks := 0;
  if Len > Length(AFile) then
    Exit(rrTooDamaged);
  Buf := nil;
  SetLength(Buf, Block);
  Bad := nil;
  IsBad := nil;
  SetLength(IsBad, K);
  for I := 0 to K - 1 do
  begin
    CopyBlock(@AFile[0], Len, Block, I, @Buf[0]);
    IsBad[I] := Crc32Of(Buf[0], Block) <> GetU32(ACrcs, 4 * Int64(I));
    if IsBad[I] then
    begin
      SetLength(Bad, Length(Bad) + 1);
      Bad[High(Bad)] := I;
    end;
  end;
  E := Length(Bad);
  AInfo.BadBlocks := E;
  if E = 0 then
    Exit(rrIntact);
  GoodParity := nil;
  for J := 0 to M - 1 do
    if (AParityOffset + (Int64(J) + 1) * Block <= Length(AFile)) and
      (Crc32Of(AFile[AParityOffset + Int64(J) * Block], Block) = GetU32(ACrcs, 4 * (Int64(K) + J))) then
    begin
      SetLength(GoodParity, Length(GoodParity) + 1);
      GoodParity[High(GoodParity)] := J;
      if Length(GoodParity) = E then
        Break;
    end;
  if Length(GoodParity) < E then
    Exit(rrTooDamaged);

  { Syndromes: each good parity block minus what the intact data blocks
    contribute leaves what the bad ones contribute. }
  Syn := nil;
  SetLength(Syn, E);
  for R := 0 to E - 1 do
  begin
    SetLength(Syn[R], Block);
    Move(AFile[AParityOffset + Int64(GoodParity[R]) * Block], Syn[R][0], Block);
    for I := 0 to K - 1 do
      if not IsBad[I] then
      begin
        CopyBlock(@AFile[0], Len, Block, I, @Buf[0]);
        MulAdd(@Syn[R][0], @Buf[0], Cauchy(GoodParity[R], I, K), Block);
      end;
  end;
  A := nil;
  SetLength(A, E * E);
  for R := 0 to E - 1 do
    for C := 0 to E - 1 do
      A[R * E + C] := Cauchy(GoodParity[R], Bad[C], K);
  if not Invert(A, E) then
    Exit(rrTooDamaged);
  Fixed := nil;
  SetLength(Fixed, Block);
  for C := 0 to E - 1 do
  begin
    FillChar(Fixed[0], Block, 0);
    for R := 0 to E - 1 do
      MulAdd(@Fixed[0], @Syn[R][0], A[C * E + R], Block);
    if Crc32Of(Fixed[0], Block) <> GetU32(ACrcs, 4 * Int64(Bad[C])) then
      Exit(rrTooDamaged);
    Start := Int64(Bad[C]) * Block;
    N := Len - Start;
    if N > Block then
      N := Block;
    if N > 0 then
      Move(Fixed[0], AFile[Start], N);
  end;
  Result := rrRepaired;
end;

initialization
  MakeCrcTable;
  MakeGfTables;
end.
