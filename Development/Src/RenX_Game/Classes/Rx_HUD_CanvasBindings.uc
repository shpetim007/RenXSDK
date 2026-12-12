/** Staged primary and secondary key bindings. Preserve aliases, compound
 * commands, modifiers, axes and bindings the editor does not own. */
class Rx_HUD_CanvasBindings extends Rx_HUD_CanvasView dependsOn(Input);

const PageSize=12;

var array<KeyBind> Draft;
var int First, Choice, Slot, Count;
var bool bCapturing, bChanged, bAccept, bFocused;
var name Conflict;
var string Message;

function Initialize(Rx_Controller OwnerPC)
{
	Draft = OwnerPC.PlayerInput.Bindings;
	Count = class'Rx_GFxFrontEnd_Settings'.default.BindingList.Length;
	Choice = Clamp(Choice,0,Max(0,Count-1));
	bCapturing = false;
	bChanged = false;
	Conflict = 'None';
	Message = "";
}

function Save()
{
	if(!bChanged)
		return;
	PC.PlayerInput.Bindings = Draft;
	PC.PlayerInput.SaveConfig();
	bChanged = false;
	Message = "";
}

function string ActionTitle(int I)
{
	return class'Rx_GFxFrontEnd_Settings'.default.BindingList[I].Alias;
}

function string CommandFor(int I)
{
	return class'Rx_GFxFrontEnd_Settings'.default.BindingList[I].Command;
}

function bool Matches(int I, string Command)
{
	local string Chain;
	if(Draft[I].Control || Draft[I].Shift || Draft[I].Alt || Left(string(Draft[I].Name),4) ~= "GBA_")
		return false;
	if(Draft[I].Command ~= Command)
		return true;
	Chain = "|"$Repl(Caps(Draft[I].Command)," ","")$"|";
	return InStr(Chain,"|"$Repl(Caps(Command)," ","")$"|")>=0;
}

function int FindBind(int Row, int Column)
{
	local string Command;
	local int I;
	Command = CommandFor(Row);
	if(Command!="")
		for(I=0; I<Draft.Length; ++I)
			if(Matches(I,Command))
			{
				if(Column==0)
					return I;
				--Column;
			}
	return -1;
}

function int Bound(name Key)
{
	local int I;
	for(I=Draft.Length-1; I>=0; --I)
		if(Draft[I].Name==Key && !Draft[I].Control && !Draft[I].Shift && !Draft[I].Alt)
			return I;
	return -1;
}

function Render()
{
	local int I, Index, Row, Column;
	local float X, Y;
	local string Caption;
	BeginView();
	Label("ACTION",633,205,225,23,Ink);
	Label("PRIMARY",869,205,176,23,Ink,1);
	Label("SECONDARY",1048,205,175,23,Ink,1);
	First = Clamp(First,0,Max(0,Count-PageSize));
	for(I=0; I<PageSize && First+I<Count; ++I)
	{
		Row = First+I;
		Y = 235+I*28;
		if(Region('Row',Row,624,Y,238,28) || (bFocused && Row==Choice))
			Rect(624,Y,610,27,Highlight);
		Label(ActionTitle(Row),633,Y+2,226,22,Ink);
		for(Column=0; Column<2; ++Column)
		{
			X = 871+Column*179;
			Index = FindBind(Row,Column);
			Caption = Index<0 ? "-" : string(Draft[Index].Name);
			if(Region('Key',Row*2+Column,X,Y,176,27) || (bFocused && Row==Choice && Column==Slot))
				Rect(X,Y,176,26,Highlight);
			Label(Caption,X+4,Y+3,168,21,(bFocused && Row==Choice && Column==Slot) ? Bright : Ink,1);
		}
	}
	ScrollBar(1238,235,PageSize*28,Count,PageSize,First);
	Region('Scroll',0,1231,235,23,PageSize*28);
	Label(Message=="" ? "Enter / A to rebind. Delete / X to clear. Esc / B to return." : Message,625,582,615,22,Dim);
	if(bCapturing)
		Dialog("BIND KEY","Press a key for "$ActionTitle(Choice)$". Escape cancels.", "CANCEL");
	else if(Conflict!='None')
		Dialog("KEY IN USE", Message,"CONFIRM","CANCEL",bAccept);
}

function SelectKey(int Row, int Column)
{
	if(Row<0 || Row>=Count)
		return;
	Choice = Row;
	Slot = Column;
	First = ScrollTo(First,Choice,Count,PageSize);
	Message = "";
}

function Capture(name Key)
{
	local int OldIndex, NewIndex;
	bCapturing = false;
	if(Key=='Escape' || Key=='XboxTypeS_B' || Key=='None')
		return;
	if(Key=='MouseX' || Key=='MouseY' || Key=='Tilde' || Key=='XboxTypeS_Start')
	{
		Message = "This key is reserved by the engine or the menu.";
		return;
	}
	OldIndex = FindBind(Choice,Slot);
	NewIndex = Bound(Key);
	if(NewIndex>=0)
	{
		if(Matches(NewIndex,CommandFor(Choice)))
		{
			Message = "This key is already assigned to the selected action.";
			return;
		}
		Conflict = Key;
		bAccept = false;
		Message = string(Key)$" is assigned to "$Draft[NewIndex].Command$
			(OldIndex<0 ? ". Replace that binding?" : (". Swap it with "$Draft[OldIndex].Name$"?"));
		return;
	}
	Bind(Key);
}

function Bind(name Key)
{
	local int OldIndex, NewIndex, Primary;
	local KeyBind Entry;
	OldIndex = FindBind(Choice,Slot);
	NewIndex = Bound(Key);
	if(OldIndex>=0)
	{
		if(NewIndex>=0)
			Draft[NewIndex].Name = Draft[OldIndex].Name;
		Draft[OldIndex].Name = Key;
	}
	else
	{
		Primary = FindBind(Choice,0);
		if(Primary>=0)
			Entry = Draft[Primary];
		else
			Entry.Command = CommandFor(Choice);
		Entry.Name = Key;
		if(NewIndex>=0)
			Draft.Remove(NewIndex,1);
		Draft.AddItem(Entry);
	}
	Message = "Binding changed. Apply to save.";
	bChanged = true;
}

function ClearBind()
{
	local int N;
	N = FindBind(Choice,Slot);
	if(N<0)
		return;
	if(InStr(Draft[N].Command,"|")>=0 && FindBind(Choice,1)<0)
	{
		Message = "This key controls multiple actions. Rebind it to move them together.";
		return;
	}
	Draft.Remove(N,1);
	Message = "Binding cleared. Apply to save.";
	bChanged = true;
}

function Confirm(bool bResult)
{
	if(bResult)
		Bind(Conflict);
	else
		Message = "";
	Conflict = 'None';
}

function bool HandleKey(name Key)
{
	if(bCapturing)
	{
		Capture(Key);
		return true;
	}
	if(Conflict!='None')
	{
		if(Key=='Escape')
			Confirm(false);
		else if(Key=='Enter')
			Confirm(bAccept);
		else if(Key=='Left' || Key=='Right' || Key=='Tab')
			bAccept = !bAccept;
		return true;
	}
	if(Count==0)
		return false;
	switch(Key)
	{
		case 'Up': case 'MouseScrollUp': SelectKey(Max(0,Choice-1),Slot); break;
		case 'Down': case 'MouseScrollDown': SelectKey(Min(Count-1,Choice+1),Slot); break;
		case 'PageUp': SelectKey(Max(0,Choice-PageSize),Slot); break;
		case 'PageDown': SelectKey(Min(Count-1,Choice+PageSize),Slot); break;
		case 'Home': SelectKey(0,Slot); break;
		case 'End': SelectKey(Count-1,Slot); break;
		case 'Left': case 'Right': SelectKey(Choice,1-Slot); break;
		case 'Enter': bCapturing=true; break;
		case 'XboxTypeS_X': case 'BackSpace': case 'Delete': ClearBind(); break;
		default: return false;
	}
	return true;
}

function bool Click(int MX, int MY)
{
	local name Action;
	local int Index;
	Pick(MX,MY,Action,Index);
	if(bCapturing)
	{
		Capture(Action=='Accept' ? 'Escape' : 'LeftMouseButton');
		return true;
	}
	if(Conflict!='None')
	{
		if(Action=='Accept' || Action=='Cancel')
			Confirm(Action=='Accept');
		return true;
	}
	switch(Action)
	{
		case 'Scroll':
			First = ScrollPosition('Scroll',Count,PageSize);
			SelectKey(Clamp(Choice,First,First+PageSize-1),Slot);
			break;
		case 'Row': SelectKey(Index,Slot); break;
		case 'Key': SelectKey(Index/2,Index%2); bCapturing=true; break;
		default: return false;
	}
	return true;
}
