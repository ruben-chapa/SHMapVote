class SHSearchEditBox extends GUIEditBox;

delegate OnEscapePressed();
delegate OnEnterPressed();
delegate OnWheelScroll(int Delta);

function InitComponent(GUIController MyController, GUIComponent MyOwner)
{
    Super.InitComponent(MyController, MyOwner);
    OnKeyEvent = SearchKeyEvent;
}

function bool SearchKeyEvent(out byte Key, out byte State, float delta)
{
    // Mouse wheel events arrive with State == 3 (IST_Release) in UT2004 GUI
    if ( State == 3 )
    {
        if ( Key == 0xEC ) // IK_MouseWheelUp
        {
            OnWheelScroll(-1);
            return True;
        }
        if ( Key == 0xED ) // IK_MouseWheelDown
        {
            OnWheelScroll(1);
            return True;
        }
    }

    if ( State == 1 )
    {
        if ( Key == 0x1B ) // IK_Escape
        {
            OnEscapePressed();
            return True;
        }
        if ( Key == 0x0D ) // IK_Enter
        {
            OnEnterPressed();
            return True;
        }
    }

    return InternalOnKeyEvent(Key, State, delta);
}

defaultproperties
{
    bConvertSpaces=False
    MaxWidth=64
}
