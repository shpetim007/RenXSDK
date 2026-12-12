/** Shared selector, checkbox, slider and dropdown behaviour for Canvas forms.
 * Each row supplies a stable key, a range and its current value at draw time.
 * Subclasses own the draft values. Moving focus never applies a setting. */
class Rx_HUD_CanvasForm extends Rx_HUD_CanvasView abstract;

enum ECanvasFieldKind
{
	CFK_List, CFK_Range, CFK_Check, CFK_Step
};

struct CanvasField
{
	var int ID, Value, Minimum, Maximum;
	var float X, Y, Width, Height;
	var ECanvasFieldKind Kind;
};

var array<CanvasField> Fields;
var int FocusID, PopupID, PopupRow, PopupTop, PopupRows, DragID;
var bool bUsingKeys;

function BeginView()
{
	Super.BeginView();
	Fields.Length = 0;
}

function Dismiss()
{
	PopupID = -1;
	DragID = -1;
	bPointerDown = false;
}

function string Describe(int ID, int Value)
{
	return string(Value);
}

function Change(int ID, int Value);

function Field(int ID, string Title, int Value, int Minimum, int Maximum, ECanvasFieldKind Kind,
	float X, float Y, float W, float H, optional float Ratio=0.52, optional bool bDisabled)
{
	local CanvasField Cell;
	local string Caption;
	local Color C;
	local bool bHot;
	local float BoxX, BoxW, Fraction, TextH;

	BoxX = X+W*Ratio;
	BoxW = W*(1-Ratio);
	TextH = FMin(23,H*0.85);
	if(!bDisabled)
	{
		Cell.ID = ID;
		Cell.Value = Clamp(Value,Minimum,Maximum);
		Cell.Minimum = Minimum;
		Cell.Maximum = Maximum;
		Cell.Kind = Kind;
		Cell.X = BoxX;
		Cell.Y = Y;
		Cell.Width = BoxW;
		Cell.Height = H;
		Fields.AddItem(Cell);
		bHot = Region('Field',ID,X,Y,W,H);
	}
	C = bDisabled ? DisabledInk : Ink;
	if(!bDisabled && (FocusID==ID || (bHot && PopupID<0)))
	{
		Rect(X,Y,W,H,Highlight);
		C = Bright;
	}
	Label(Title,X+5,Y+(H-TextH)*0.5,W*Ratio-11,TextH,C);
	if(Kind==CFK_Check)
	{
		Rect(BoxX+BoxW-30,Y+3,24,H-6,Backdrop);
		Rect(BoxX+BoxW-29,Y+4,22,H-8,Border);
		Rect(BoxX+BoxW-27,Y+6,18,H-12,Backdrop);
		if(Value!=0)
			Label("X",BoxX+BoxW-28,Y+1,20,H-2,C,1);
		return;
	}
	Caption = Describe(ID,Value);
	Rect(BoxX,Y+2,BoxW,H-4,Backdrop);
	if(Kind==CFK_Range)
	{
		Fraction = FClamp(float(Value-Minimum)/Max(1,Maximum-Minimum),0,1);
		Rect(BoxX,Y+H-5,BoxW,2,Border);
		Rect(BoxX,Y+H-6,BoxW*Fraction,3,Ink);
		Rect(BoxX+(BoxW-5)*Fraction,Y+H-11,5,10,C);
		Label(Caption,BoxX+4,Y+1,BoxW-8,H-8,C,1);
	}
	else
	{
		Label(Caption,BoxX+21,Y+(H-TextH)*0.5,BoxW-42,TextH,C,1);
		Label("<",BoxX+2,Y+1,17,H-2,C,1);
		Label(">",BoxX+BoxW-19,Y+1,17,H-2,C,1);
	}
}

function RenderPopup()
{
	local int N, I, Value;
	local CanvasField Cell;
	local float X, Y, W;
	if(PopupID<0)
		return;
	N = Fields.Find('ID',PopupID);
	if(N<0)
	{
		Dismiss();
		return;
	}
	Cell = Fields[N];
	PopupRows = Min(9,Cell.Maximum-Cell.Minimum+1);
	PopupTop = ScrollTo(PopupTop,PopupRow-Cell.Minimum,Cell.Maximum-Cell.Minimum+1,PopupRows);
	W = FMax(206,Cell.Width);
	X = FMin(1350-W, Cell.X);
	Y = Cell.Y+Cell.Height;
	if(Y+PopupRows*29 > 730)
		Y = Cell.Y-PopupRows*29;
	Controls.Length = 0;
	Rect(X-2,Y-2,W+4,PopupRows*29+4,MakeColor(3,14,26,255));
	Panel(X-2,Y-2,W+4,PopupRows*29+4);
	for(I=0; I<PopupRows; ++I)
	{
		Value = I+PopupTop+Cell.Minimum;
		if(Region('Option',Value,X,Y+I*29,W,29) || PopupRow==Value)
			Rect(X,Y+I*29,W-10,28,Highlight);
		Label(Describe(PopupID,Value),X+9,Y+I*29+3,W-24,23,Value==Cell.Value ? Bright : Ink);
	}
	ScrollBar(X+W-9,Y,PopupRows*29,Cell.Maximum-Cell.Minimum+1,PopupRows,PopupTop);
}

function ShiftField(CanvasField Cell, int Delta)
{
	local int Value;
	Value = Cell.Value+Delta;
	if(Cell.Kind==CFK_Check)
		Value = 1-Cell.Value;
	else if(Cell.Kind==CFK_List)
	{
		if(Value>Cell.Maximum) Value=Cell.Minimum;
		if(Value<Cell.Minimum) Value=Cell.Maximum;
	}
	Change(Cell.ID,Clamp(Value,Cell.Minimum,Cell.Maximum));
}

function SelectField(CanvasField Cell)
{
	if(Cell.Kind==CFK_List)
	{
		PopupID = Cell.ID;
		PopupRow = Cell.Value;
		PopupTop = Max(0,Cell.Value-Cell.Minimum-3);
	}
	else
		ShiftField(Cell,1);
}

function Drag()
{
	local int N, Next;
	local CanvasField Cell;
	if(DragID<0 || !bPointerDown)
		return;
	N = Fields.Find('ID',DragID);
	if(N<0)
		return;
	Cell = Fields[N];
	Next = Round(Cell.Minimum+(Cell.Maximum-Cell.Minimum)*FClamp((PointerX-Cell.X)/Cell.Width,0,1));
	if(Cell.Value!=Next)
		Change(DragID,Next);
}

function bool FieldClick(name Action, int Index)
{
	local int N;
	local CanvasField Cell;
	bUsingKeys = false;
	if(PopupID>=0)
	{
		if(Action=='Option')
			Change(PopupID,Index);
		Dismiss();
		return true;
	}
	if(Action!='Field')
		return false;
	N = Fields.Find('ID',Index);
	if(N<0)
		return false;
	Cell = Fields[N];
	FocusID = Cell.ID;
	if(Cell.Kind==CFK_Range && PointerX>=Cell.X)
	{
		DragID = Cell.ID;
		bPointerDown = true;
		Drag();
	}
	else if(Cell.Kind!=CFK_Check && PointerX>=Cell.X && PointerX<Cell.X+19)
		ShiftField(Cell,-1);
	else if(Cell.Kind!=CFK_Check && PointerX>=Cell.X+Cell.Width-19)
		ShiftField(Cell,1);
	else
		SelectField(Cell);
	return true;
}

function bool FieldKey(name Key)
{
	local int N, Direction;
	local CanvasField Cell;
	if(Fields.Length==0)
		return false;
	bUsingKeys = true;
	N = Max(0,Fields.Find('ID',FocusID));
	Cell = Fields[N];
	Direction = (Key=='Up' || Key=='Left' || Key=='MouseScrollUp' || Key=='PageUp') ? -1 : 1;
	if(PopupID>=0)
	{
		if(Key=='Escape' || Key=='RightMouseButton')
			Dismiss();
		else if(Key=='Enter' || Key=='SpaceBar')
		{
			Change(PopupID,PopupRow);
			Dismiss();
		}
		else if(Key=='Up' || Key=='Down' || Key=='MouseScrollUp' || Key=='MouseScrollDown' ||
				Key=='PageUp' || Key=='PageDown')
			PopupRow = Clamp(PopupRow+Direction*((Key=='PageUp' || Key=='PageDown') ? 8 : 1),Cell.Minimum,Cell.Maximum);
		return true;
	}
	switch(Key)
	{
		case 'Up': case 'Down': case 'MouseScrollUp': case 'MouseScrollDown':
			FocusID = Fields[(Fields.Length+N+Direction)%Fields.Length].ID;
			break;
		case 'Home': FocusID=Fields[0].ID; break;
		case 'End': FocusID=Fields[Fields.Length-1].ID; break;
		case 'Left': case 'Right': ShiftField(Cell,Direction); break;
		case 'Enter': case 'SpaceBar': SelectField(Cell); break;
		default: return false;
	}
	return true;
}

defaultproperties
{
	DragID=-1
	PopupID=-1
}
